function getAllowedStagingEmails() {
  return String(process.env.STAGING_ACCOUNT_EMAILS || '')
    .split(',')
    .map((value) => value.trim().toLowerCase())
    .filter(Boolean);
}

function isStagingAccessEnabled() {
  return process.env.NODE_ENV !== 'production' &&
    process.env.STAGING_ACCESS_ENABLED === 'true' &&
    getAllowedStagingEmails().length > 0;
}

function requireStagingAccess(req, res, next) {
  if (!isStagingAccessEnabled()) {
    return res.status(403).json({
      message: 'Staging access is disabled: require non-production mode, STAGING_ACCESS_ENABLED=true, and a non-empty STAGING_ACCOUNT_EMAILS allowlist.',
    });
  }
  next();
}

module.exports = {
  getAllowedStagingEmails,
  isStagingAccessEnabled,
  requireStagingAccess,
};
