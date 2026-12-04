const express = require('express');
const cors = require('cors');
const jwt = require('jsonwebtoken');
const authRoutes = require('./modules/auth/routes');
const cooperativeRoutes = require('./modules/cooperative/routes');
const accountingRoutes = require('./modules/accounting/routes');
const stagingRoutes = require('./modules/staging/routes');
const stagingMemberRoutes = require('./modules/staging/memberRoutes');

const app = express();

app.use(cors());
app.use(express.json());

app.get('/', (req, res) => {
  res.send('MAIS Coop API is running!');
});

app.use('/api/auth', authRoutes);
app.get('/api/cooperative/dashboard', (req, res, next) => {
  const authorization = req.headers.authorization || '';
  const token = authorization.startsWith('Bearer ')
    ? authorization.slice(7)
    : '';
  const payload = token ? jwt.decode(token) : null;
  const isStagingToken = payload?.staging === true ||
    payload?.tokenPurpose === 'staging' ||
    payload?.aud === 'mais-coop-staging' ||
    (Array.isArray(payload?.aud) && payload.aud.includes('mais-coop-staging'));
  if (!isStagingToken) return next();

  const originalUrl = req.url;
  req.url = '/dashboard';
  return stagingRoutes(req, res, (error) => {
    req.url = originalUrl;
    next(error);
  });
});
app.use('/api/cooperative', cooperativeRoutes);
app.use('/api/cooperative/accounting', accountingRoutes);
app.use('/api/staging', stagingRoutes);
app.use('/api/staging/member', stagingMemberRoutes);

module.exports = app;
