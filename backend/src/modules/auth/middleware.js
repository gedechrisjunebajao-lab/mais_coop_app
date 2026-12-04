const jwt = require('jsonwebtoken');

function authenticate(req, res, next) {
  const authorization = req.headers.authorization;
  if (!authorization?.startsWith('Bearer ')) {
    return res.status(401).json({ message: 'Authentication required.' });
  }
  try {
    req.user = jwt.verify(
      authorization.slice(7),
      process.env.JWT_SECRET || 'development-only-change-me',
      {
        issuer: 'mais-coop',
        audience: 'mais-coop-app',
      },
    );
    if (
      req.user.staging === true ||
      req.user.tokenPurpose === 'staging' ||
      req.user.aud === 'mais-coop-staging'
    ) {
      return res.status(403).json({ message: 'Staging sessions cannot access normal application APIs.' });
    }
    next();
  } catch (_error) {
    return res.status(401).json({ message: 'Session expired or invalid.' });
  }
}

function authorize(...roles) {
  return (req, res, next) => {
    if (!req.user || (roles.length && !roles.includes(req.user.role))) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    next();
  };
}

module.exports = { authenticate, authorize };
