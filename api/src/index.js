require('dotenv').config();
const express = require('express');
const cors = require('cors');

const systemRoutes = require('./routes/system');
const checkinRoutes = require('./routes/checkin');
const ptRoutes = require('./routes/pt');
const billingRoutes = require('./routes/billing');
const reportingRoutes = require('./routes/reporting');

const app = express();
app.use(cors());
app.use(express.json());

app.use('/api', systemRoutes);
app.use('/api/system', systemRoutes);
app.use('/api/checkin', checkinRoutes);
app.use('/api/pt', ptRoutes);
app.use('/api/billing', billingRoutes);
app.use('/api/reporting', reportingRoutes);

app.use((err, _req, res, _next) => {
  const status = err.status || (err.type === 'entity.parse.failed' ? 400 : 500);
  res.status(status).json({
    ok: false,
    error: { message: err.message || 'Internal server error' },
  });
});

const PORT = Number(process.env.PORT || 4000);
app.listen(PORT, () => {
  console.log(`FitLife Hub Demo API listening on http://localhost:${PORT}`);
});
