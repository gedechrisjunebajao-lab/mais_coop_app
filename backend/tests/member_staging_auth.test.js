const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const User = require('../src/modules/users/User');
const Account = require('../src/modules/users/Account');
const {
  authenticateStagingMember,
  verifyStagingToken,
} = require('../src/modules/staging/memberMiddleware');
const {
  isStagingAccessEnabled,
} = require('../src/modules/staging/stagingConfig');

const secret = 'member-staging-auth-test-secret';
const validClaims = {
  sub: '507f1f77bcf86cd799439011',
  role: 'member',
  staging: true,
  tokenPurpose: 'staging',
};

function signToken(claims = validClaims, options = {}) {
  return jwt.sign(claims, secret, {
    expiresIn: '1h',
    issuer: 'mais-coop',
    audience: 'mais-coop-staging',
    ...options,
  });
}

function withEnvironment(values, callback) {
  const prior = new Map(
    Object.keys(values).map((key) => [key, process.env[key]]),
  );
  Object.assign(process.env, values);
  try {
    return callback();
  } finally {
    for (const [key, value] of prior) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
}

test('staging member token validates signature, issuer, audience, purpose, role, and expiry', () => {
  withEnvironment({ JWT_SECRET: secret }, () => {
    assert.equal(verifyStagingToken(signToken()).sub, validClaims.sub);
    assert.throws(() =>
      verifyStagingToken(signToken(validClaims, { issuer: 'other-issuer' })),
    );
    assert.throws(() =>
      verifyStagingToken(signToken(validClaims, { audience: 'mais-coop-app' })),
    );
    assert.throws(() =>
      verifyStagingToken(signToken({ ...validClaims, tokenPurpose: 'normal' })),
    );
    assert.throws(() =>
      verifyStagingToken(signToken({ ...validClaims, role: 'cashier' })),
    );
    assert.throws(() =>
      verifyStagingToken(signToken(validClaims, { expiresIn: '-1s' })),
    );
  });
});

test('staging access remains disabled in production', () => {
  withEnvironment({
    NODE_ENV: 'production',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: 'member@example.test',
  }, () => {
    assert.equal(isStagingAccessEnabled(), false);
  });
});

test('member middleware reloads and rechecks allowlist and account status', async () => {
  const originalFindById = User.findById;
  const originalFindOne = Account.findOne;
  const originalEnvironment = new Map(
    ['JWT_SECRET', 'NODE_ENV', 'STAGING_ACCESS_ENABLED', 'STAGING_ACCOUNT_EMAILS']
      .map((key) => [key, process.env[key]]),
  );
  const user = {
    _id: { toString: () => validClaims.sub },
    userId: 'USR-100',
    memberId: 'MEM-100',
    email: 'member@example.test',
    role: 'member',
    accountStatus: 'Active',
    membershipStatus: 'Active',
  };
  const account = { accountStatus: 'Active', memberId: 'MEM-100' };
  User.findById = () => ({ select: async () => user });
  Account.findOne = () => ({ select: async () => account });
  Object.assign(process.env, {
    JWT_SECRET: secret,
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: 'member@example.test',
  });

  try {
    const attempt = async () => {
      const request = {
        headers: { authorization: `Bearer ${signToken()}` },
      };
      const response = {
        statusCode: null,
        body: null,
        status(code) {
          this.statusCode = code;
          return this;
        },
        json(body) {
          this.body = body;
          return this;
        },
      };
      let nextCalled = false;
      await authenticateStagingMember(request, response, () => {
        nextCalled = true;
      });
      return { request, response, nextCalled };
    };

    const allowed = await attempt();
    assert.equal(allowed.nextCalled, true);
    assert.equal(allowed.request.memberUser, user);
    assert.equal(allowed.request.memberAccount, account);
    assert.equal(allowed.request.user.memberId, 'MEM-100');

    user.membershipStatus = 'Suspended';
    const inactiveMembership = await attempt();
    assert.equal(inactiveMembership.nextCalled, false);
    assert.equal(inactiveMembership.response.statusCode, 403);
    user.membershipStatus = 'Active';

    account.accountStatus = 'Inactive';
    const inactiveAccount = await attempt();
    assert.equal(inactiveAccount.nextCalled, false);
    assert.equal(inactiveAccount.response.statusCode, 403);
    account.accountStatus = 'Active';

    account.memberId = 'OTHER-MEMBER';
    const mismatchedIdentity = await attempt();
    assert.equal(mismatchedIdentity.nextCalled, false);
    assert.equal(mismatchedIdentity.response.statusCode, 403);
    account.memberId = 'MEM-100';

    process.env.STAGING_ACCOUNT_EMAILS = 'another@example.test';
    const denied = await attempt();
    assert.equal(denied.nextCalled, false);
    assert.equal(denied.response.statusCode, 403);
  } finally {
    User.findById = originalFindById;
    Account.findOne = originalFindOne;
    for (const [key, value] of originalEnvironment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
