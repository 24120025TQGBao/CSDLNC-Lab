"""Tổng hợp log đo của bench/banle/run_banle_benchmark.sh thành bảng Markdown và file .sqlplan.

Cách dùng: python bench/banle/tong_hop_ket_qua.py bench/banle/results
"""
import glob
import os
import re
import statistics
import sys
import xml.etree.ElementTree as ET

NS = "{http://schemas.microsoft.com/sqlserver/2004/07/showplan}"
CFGS = ["C0_Baseline", "C1_Nhom1", "C2_Nhom1_KB8moi", "C3_Nhom1_Nhom2"]
RE_BEGIN = re.compile(r"^@@BEGIN (\S+)")
RE_END = re.compile(r"^@@END (\S+) n=(\d+) elapsed_us=(\d+) cpu_ms=(-?[\d.]+) lr=(-?\d+)")
RE_IO = re.compile(r"Table '([^']+)'\. Scan count (\d+), logical reads (\d+)")
SCAN_OPS = {"Index Seek", "Index Scan", "Clustered Index Seek", "Clustered Index Scan", "Key Lookup",
            "RID Lookup", "Table Scan", "Clustered Index Update", "Index Delete", "Index Insert",
            "Clustered Index Insert", "Clustered Index Delete", "Index Update"}


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def parse_blocks(text):
    """Trả về {ca: {"elapsed_us", "cpu_ms", "lr", "io": {bảng: [scan, lr]}, "body": str}}."""
    out, cur, body = {}, None, []
    for line in text.splitlines():
        m = RE_BEGIN.match(line.strip())
        if m:
            cur, body = m.group(1), []
            continue
        m = RE_END.match(line.strip())
        if m and cur == m.group(1):
            io = {}
            for b in body:
                for t, sc, lr in RE_IO.findall(b):
                    if t.startswith("#") or t.startswith("@"):
                        t = "(bảng tạm)"
                    cnt = io.setdefault(t, [0, 0])
                    cnt[0] += int(sc)
                    cnt[1] += int(lr)
            n = int(m.group(2))
            io = {t: [v[0] / n, v[1] / n] for t, v in io.items()}
            out[cur] = {"n": n, "elapsed_us": int(m.group(3)), "cpu_ms": float(m.group(4)), "lr": int(m.group(5)),
                        "io": io, "body": "\n".join(body)}
            cur = None
            continue
        if cur:
            body.append(line)
    return out


def plan_ops(xml_docs):
    ops = []
    for doc in xml_docs:
        try:
            root = ET.fromstring(doc)
        except ET.ParseError:
            continue
        for rel in root.iter(NS + "RelOp"):
            op = rel.get("PhysicalOp")
            if op not in SCAN_OPS:
                continue
            obj = None
            for child in rel:
                o = child.find(NS + "Object")
                if o is not None:
                    obj = o
                    break
            if obj is None:
                continue
            table = (obj.get("Table") or "").strip("[]")
            index = (obj.get("Index") or "").strip("[]")
            if table.startswith("#") or table.startswith("@") or not table:
                continue
            item = f"{op} `{table}.{index}`" if index else f"{op} `{table}`"
            if item not in ops:
                ops.append(item)
    return ops


def split_plans(text):
    res = {}
    for name, body in re.findall(r"@@BEGIN (\S+)\n(.*?)\n@@END \1 ", text, flags=re.S):
        res[name] = re.findall(r"<ShowPlanXML.*?</ShowPlanXML>", body, flags=re.S)
    return res


def merge_plans(docs):
    """Gộp nhiều ShowPlanXML (mỗi câu lệnh một tài liệu) thành một file .sqlplan mở được trong SSMS."""
    if not docs:
        return None
    first = docs[0]
    stmts = []
    for d in docs:
        m = re.search(r"<Statements>(.*)</Statements>", d, flags=re.S)
        if m:
            stmts.append(m.group(1))
    return re.sub(r"<Statements>.*</Statements>", lambda _: "<Statements>" + "".join(stmts) + "</Statements>",
                  first, count=1, flags=re.S)


def fmt(n):
    return f"{n:,.0f}".replace(",", ".") if n >= 10 else f"{n:.1f}".replace(".", ",")


def fmt_ms(us):
    ms = us / 1000.0
    s = f"{ms:,.3f}" if ms < 1 else (f"{ms:,.2f}" if ms < 100 else f"{ms:,.0f}")
    return s.replace(",", "_").replace(".", ",").replace("_", ".")


def main(out_dir, cfgs=None, outname="tong_hop.md", glob_mau="lan*"):
    cfgs = cfgs or CFGS
    raw = os.path.join(out_dir, "raw")
    summary = {}
    for cfg in cfgs:
        runs = sorted(glob.glob(os.path.join(raw, f"{cfg}_{glob_mau}.txt")))
        if not runs:
            continue
        parsed = [parse_blocks(read(p)) for p in runs]
        cases = list(parsed[0].keys())
        plans = split_plans(read(os.path.join(raw, f"{cfg}_plan.txt"))) if os.path.exists(
            os.path.join(raw, f"{cfg}_plan.txt")) else {}
        os.makedirs(os.path.join(out_dir, "plans"), exist_ok=True)
        for case in cases:
            vals = [p[case] for p in parsed if case in p]
            el = [v["elapsed_us"] for v in vals]
            lr_med = statistics.median_low([v["lr"] for v in vals])
            dai_dien = next(v for v in vals if v["lr"] == lr_med)
            summary.setdefault(case, {})[cfg] = {
                "elapsed_med": statistics.median(el), "elapsed_min": min(el), "elapsed_max": max(el),
                "cpu_med": statistics.median(v["cpu_ms"] for v in vals),
                "lr_med": lr_med,
                "io": dai_dien["io"], "n": len(vals), "lap": dai_dien["n"],
                "ops": plan_ops(plans.get(case, [])),
            }
            merged = merge_plans(plans.get(case, []))
            if merged:
                with open(os.path.join(out_dir, "plans", f"{cfg}_{case}.sqlplan"), "w", encoding="utf-8") as f:
                    f.write(merged)

    lines = ["# Kết quả đo tự động (tạo bởi tong_hop_ket_qua.py)", "",
             "Mỗi lần đo lặp ca tối đa 200 lần (thủ tục: 50) trong 2 giây rồi lấy trung bình mỗi lần gọi; cột Elapsed là trung vị của các lần đo (warm cache). LR = logical reads mỗi lần gọi.", ""]
    lines += ["| Ca | Cấu hình | Lặp/lần đo | Elapsed trung vị (ms/lần gọi) | Min–Max (ms) | CPU (ms) | LR (phiên) | LR theo bảng (STATISTICS IO) | Toán tử truy cập (actual plan) |",
              "|---|---|---:|---:|---:|---:|---:|---|---|"]
    for case, per in summary.items():
        for cfg in cfgs:
            if cfg not in per:
                continue
            r = per[cfg]
            io = ", ".join(f"{t} {fmt(v[1])}" for t, v in sorted(r["io"].items(), key=lambda x: -x[1][1]) if v[1] > 0)
            lines.append(f"| {case} | {cfg} | {r['lap']} | {fmt_ms(r['elapsed_med'])} | {fmt_ms(r['elapsed_min'])}–{fmt_ms(r['elapsed_max'])} | "
                         f"{r['cpu_med']:.2f} | {fmt(r['lr_med'])} | {io} | {'; '.join(r['ops'])} |")
    for cfg in cfgs:
        p = os.path.join(raw, f"{cfg}_kich_thuoc.txt")
        if os.path.exists(p):
            lines += ["", f"## Kích thước index — {cfg}", "", "```", read(p).strip(), "```"]
    for f in ("tao_index_nhom1.txt", "tao_index_nhom2.txt", "tao_ung_vien_loai.txt"):
        p = os.path.join(raw, f)
        if os.path.exists(p):
            lines += ["", f"## Thời gian tạo index ({f})", "", "```", read(p).strip(), "```"]
    with open(os.path.join(out_dir, outname), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("Wrote", os.path.join(out_dir, outname))


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) >= 3:
        main(a[0], a[1].split(","), a[2], a[3] if len(a) > 3 else "lan*")
    else:
        main(a[0] if a else "bench/banle/results")
