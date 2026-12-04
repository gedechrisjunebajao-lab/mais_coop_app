const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { randomUUID } = require('crypto');
const User = require('../users/User');
const { authenticate } = require('./middleware');
const { buildEffectivePermissions } = require('./permissions');

const router = express.Router();

function createAccessToken(user) {
  return jwt.sign(
    {
      sub: user._id.toString(),
      userId: user.userId,
      memberId: user.memberId,
      role: user.role,
      tokenPurpose: 'normal',
    },
    process.env.JWT_SECRET || 'development-only-change-me',
    {
      expiresIn: process.env.JWT_EXPIRES_IN || '12h',
      issuer: 'mais-coop',
      audience: 'mais-coop-app',
    },
  );
}

function serializeUser(user) {
  return {
    id: user.userId,
    memberId: user.memberId,
    name: `${user.firstName} ${user.lastName}`.trim(),
    role: user.role,
  };
}

router.post('/login', async (req, res) => {
  try {
    const email = String(req.body.email || '').trim().toLowerCase();
    const password = String(req.body.password || '');
    if (!email || !password) {
      return res.status(400).json({ message: 'Email and password are required.' });
    }
    const user = await User.findOne({ email, accountStatus: 'Active' }).select('+passwordHash');
    if (!user || !(await bcrypt.compare(password, user.passwordHash))) {
      return res.status(401).json({ message: 'Invalid email or password.' });
    }
    await User.updateOne({ _id: user._id }, { $set: { lastLoginAt: new Date() } });
    res.json({
      accessToken: createAccessToken(user),
      user: serializeUser(user),
    });
  } catch (error) {
    console.error('Authentication database request failed:', error.message);
    res.status(503).json({ message: 'Authentication service is temporarily unavailable.' });
  }
});

router.post('/register', async (req, res) => {
  try {
    const fullName = String(req.body.fullName || '').trim().replace(/\s+/g, ' ');
    const email = String(req.body.email || '').trim().toLowerCase();
    const password = String(req.body.password || '');
    const nameParts = fullName.split(' ').filter(Boolean);

    if (nameParts.length < 2) {
      return res.status(400).json({ message: 'Enter your first and last name.' });
    }
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
      return res.status(400).json({ message: 'Enter a valid email address.' });
    }
    if (password.length < 8) {
      return res.status(400).json({ message: 'Password must be at least 8 characters.' });
    }

    const existingUser = await User.findOne({ email }).select('_id');
    if (existingUser) {
      return res.status(409).json({ message: 'An account with this email already exists. Sign in instead.' });
    }

    const passwordHash = await bcrypt.hash(password, 12);
    const user = await User.create({
      userId: `MEM-${randomUUID()}`,
      firstName: nameParts.shift(),
      lastName: nameParts.join(' '),
      email,
      passwordHash,
      role: 'member',
      membershipStatus: 'Inactive',
      profileCompletionStatus: 'Incomplete',
      accountStatus: 'Active',
    });

    return res.status(201).json({
      accessToken: createAccessToken(user),
      user: serializeUser(user),
    });
  } catch (error) {
    if (error.code === 11000 && error.keyPattern?.email) {
      return res.status(409).json({ message: 'An account with this email already exists. Sign in instead.' });
    }
    console.error('Account registration failed:', error.message);
    return res.status(503).json({ message: 'Account registration is temporarily unavailable.' });
  }
});

router.get('/me', authenticate, async (req, res) => {
  const user = await User.findById(req.user.sub);
  if (!user) return res.status(401).json({ message: 'User not found.' });
  res.json(serializeUser(user));
});

/**
 * Effective module permissions for the authenticated session. Derived from
 * the JWT role and the canonical backend grant table only.
 */
router.get('/permissions', authenticate, (req, res) => {
  res.json(buildEffectivePermissions(req.user));
});

module.exports = router;
