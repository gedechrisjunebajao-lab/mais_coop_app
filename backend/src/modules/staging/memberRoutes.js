const express = require('express');
const {
  MemberApplicationError,
  getApplications,
  getDashboard,
  getEligibility,
  getLoanProducts,
  getRepayments,
  submitApplication,
  submitRepayment,
} = require('../cooperative/memberDataService');
const { authenticateStagingMember } = require('./memberMiddleware');

const router = express.Router();
router.use(authenticateStagingMember);

router.get('/dashboard', async (req, res) => {
  try {
    return res.json(await getDashboard(req.memberUser, req.memberAccount));
  } catch (error) {
    console.error('Staging member dashboard failed:', error.message);
    return res.status(503).json({ message: 'Member dashboard data is temporarily unavailable.' });
  }
});

router.get('/applications', async (req, res) => {
  try {
    return res.json(await getApplications(req.memberUser._id));
  } catch (error) {
    console.error('Staging member applications retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member applications are temporarily unavailable.' });
  }
});

router.get('/repayments', async (req, res) => {
  try {
    return res.json(await getRepayments(req.memberUser._id));
  } catch (error) {
    console.error('Staging member repayments retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member repayment data is temporarily unavailable.' });
  }
});

router.get('/loan-products', async (_req, res) => {
  try {
    return res.json(await getLoanProducts());
  } catch (error) {
    console.error('Staging member loan products retrieval failed:', error.message);
    return res.status(503).json({ message: 'Loan products are temporarily unavailable.' });
  }
});

router.get('/eligibility', async (req, res) => {
  try {
    return res.json(await getEligibility(req.memberUser, req.memberAccount));
  } catch (error) {
    console.error('Staging member eligibility retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member eligibility data is temporarily unavailable.' });
  }
});

router.post('/applications', async (req, res) => {
  try {
    const application = await submitApplication(
      req.memberUser,
      req.memberAccount,
      req.body,
    );
    return res.status(201).json(application);
  } catch (error) {
    if (error instanceof MemberApplicationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    console.error('Staging member loan application failed:', error.message);
    return res.status(503).json({ message: 'Loan application could not be submitted.' });
  }
});

router.post('/repayments', async (req, res) => {
  try {
    const repayment = await submitRepayment(
      req.memberUser,
      req.memberAccount,
      req.body,
    );
    return res.status(201).json(repayment);
  } catch (error) {
    if (error instanceof MemberApplicationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    console.error('Staging member repayment failed:', error.message);
    return res.status(503).json({ message: 'Repayment could not be submitted.' });
  }
});

module.exports = router;
