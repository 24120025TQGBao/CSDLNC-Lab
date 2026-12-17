FROM mcr.microsoft.com/mssql/server:2022-latest

ENV ACCEPT_EULA=Y \
    MSSQL_PID=Developer \
    MSSQL_AGENT_ENABLED=true

USER root
WORKDIR /workspace

COPY db/ /workspace/db/
COPY data-gen/ /workspace/data-gen/
COPY docker/init-db.sh /workspace/docker/init-db.sh

RUN chmod +x /workspace/docker/init-db.sh \
    && mkdir -p /seed \
    && chown -R mssql:root /workspace /seed

USER mssql
EXPOSE 1433
