const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../users/User');
const Account = require('../users/Account');
const {
  getAllowedStagingEmails,
  isStagingAccessEnabled,
} = require('./stagingConfig');

function verifyStagingToken(token) {
  const claims = jwt.verify(
    token,
    process.env.JWT_SECRET || 'development-only-change-me',
    {
      algorithms: ['HS256'],
      issuer: 'mais-coop',
      audience: 'mais-coop-staging',
    },
  );
  if (
    claims.staging !== true ||
    claims.tokenPurpose !== 'staging' ||
    claims.role !== 'member' ||
    typeof claims.sub !== 'string'
  ) {
    throw new Error('Invalid staging member token purpose or role.');
  }
  return claims;
}

async function authenticateStagingMember(req, res, next) {
  if (!isStagingAccessEnabled()) {
    return res.status(403).json({
      message: 'Staging access is disabled: require non-production mode, STAGING_ACCESS_ENABLED=true, and a non-empty STAGING_ACCOUNT_EMAILS allowlist.',
    });
  }

  const authorization = req.headers.authorization;
  if (!authorization?.startsWith('Bearer ')) {
    return res.status(401).json({ message: 'Staging member authentication required.' });
  }

  let claims;
  try {
    claims = verifyStagingToken(authorization.slice(7));
  } catch (_error) {
    return res.status(401).json({ message: 'Staging member session is invalid or expired.' });
  }
  if (!mongoose.isValidObjectId(claims.sub)) {
    return res.status(401).json({ message: 'Staging member session identity is invalid.' });
  }

  try {
    const user = await User.findById(claims.sub).select(
      '_id userId memberId firstName middleName lastName email phoneNumber membershipDate membershipStatus accountStatus profileCompletionStatus role',
    );
    if (!user || user.role !== 'member') {
      return res.status(401).json({ message: 'Staging member account was not found.' });
    }

    if (!getAllowedStagingEmails().includes(String(user.email).trim().toLowerCase())) {
      return res.status(403).json({ message: 'Member is no longer authorized for staging access.' });
    }
    if (user.accountStatus !== 'Active' || user.membershipStatus !== 'Active') {
      return res.status(403).json({ message: 'Member account or membership is no longer active.' });
    }

    const account = await Account.findOne({ userId: user._id }).select(
      'memberId accountStatus shareCapital savingsBalance availableBalance totalContributions activeLoanBalance outstandingLoanBalance totalRepayments lastTransactionAt',
    );
    if (!account || account.accountStatus !== 'Active') {
      return res.status(403).json({ message: 'Active member financial account is required.' });
    }
    if (user.memberId && user.memberId !== account.memberId) {
      return res.status(403).json({ message: 'Member and financial account identity does not match.' });
    }

    req.user = {
      ...claims,
      sub: user._id.toString(),
      userId: user.userId,
      memberId: user.memberId || account.memberId,
      role: user.role,
    };
    req.memberUser = user;
    req.memberAccount = account;
    return next();
  } catch (error) {
    console.error('Staging member authentication failed:', error.message);
    return res.status(503).json({ message: 'Staging member service is temporarily unavailable.' });
  }
}

module.exports = { authenticateStagingMember, verifyStagingToken };
