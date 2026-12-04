/**
 * Canonical backend authorization definition for the fifteen cooperative
 * modules.
 *
 * The mobile client mirrors these grants only to decide which navigation and
 * action affordances to render. Every protected request is authorized here,
 * from the authenticated JWT role. No role or permission value supplied by a
 * client is ever trusted.
 *
 * Scope note (approved for M1/M2): the cooperative is modelled as a
 * single-branch deployment. Role grants and explicit record ownership checks
 * provide the authorization scope. No branch field exists on User, Account,
 * Loan, or Transaction, so branch-scoped rules must not be invented here.
 */

const MODULE_CODES = Object.freeze([
  '01',
  '02',
  '03',
  '04',
  '05',
  '06',
  '07',
  '08',
  '09',
  '10',
  '11',
  '12',
  '13',
  '14',
  '15',
]);

const ACTIONS = Object.freeze([
  'view',
  'create',
  'edit',
  'verify',
  'approve',
  'post',
  'generate',
  'export',
  'reconcile',
  'administer',
]);

const ROLES = Object.freeze([
  'member',
  'loanOfficer',
  'accountingOfficer',
  'bookkeepingOfficer',
  'cashier',
  'headAdmin',
  'itAdmin',
]);

const PERMISSION_VERSION = 1;

/**
 * Role-to-module grants. Keep this table aligned with the mobile navigation
 * mirror in lib/core/authorization/access_control.dart. The backend table is
 * the authority; a divergence is a defect.
 */
const ROLE_GRANTS = Object.freeze({
  loanOfficer: Object.freeze({
    '01': Object.freeze(['view']),
    '02': Object.freeze(['view', 'edit']),
    '06': Object.freeze(['view']),
    '07': Object.freeze(['view', 'edit']),
    '08': Object.freeze(['view', 'generate']),
    '11': Object.freeze(['view', 'create']),
    '15': Object.freeze(['view', 'edit']),
  }),
  cashier: Object.freeze({
    '01': Object.freeze(['view']),
    '02': Object.freeze(['view']),
    '03': Object.freeze(['view', 'create', 'edit']),
    '04': Object.freeze(['view', 'create', 'edit']),
    '11': Object.freeze(['view', 'post', 'edit']),
  }),
  bookkeepingOfficer: Object.freeze({
    '03': Object.freeze(['view', 'verify']),
    '04': Object.freeze(['view', 'verify']),
    '05': Object.freeze(['view', 'create', 'edit', 'verify']),
    '10': Object.freeze(['view', 'reconcile', 'verify']),
    '13': Object.freeze(['view', 'reconcile', 'verify']),
  }),
  accountingOfficer: Object.freeze({
    '05': Object.freeze(['view', 'approve', 'post', 'administer']),
    '06': Object.freeze(['view']),
    '09': Object.freeze(['view']),
    '10': Object.freeze(['view', 'approve']),
    '11': Object.freeze(['view', 'approve']),
    '12': Object.freeze(['view', 'generate', 'export']),
    '13': Object.freeze(['view', 'approve']),
    '14': Object.freeze(['view', 'generate', 'verify']),
  }),
  headAdmin: Object.freeze({
    '01': Object.freeze(['view']),
    '02': Object.freeze(['view']),
    '06': Object.freeze(['view']),
    '07': Object.freeze(['view']),
    '09': Object.freeze(['view']),
    '12': Object.freeze(['view']),
    '13': Object.freeze(['view']),
    '14': Object.freeze(['view']),
    '15': Object.freeze(['view', 'approve']),
  }),
  // IT administration is deliberately separated from financial authority.
  itAdmin: Object.freeze({}),
  // Members and employees use their dedicated workspaces, not the staff
  // financial module catalogue.
  member: Object.freeze({}),
  employee: Object.freeze({}),
});

function normalizeRole(role) {
  return typeof role === 'string' && ROLES.includes(role) ? role : null;
}

function isKnownModule(moduleCode) {
  return MODULE_CODES.includes(moduleCode);
}

function isKnownAction(action) {
  return ACTIONS.includes(action);
}

function grantedActions(role, moduleCode) {
  const normalizedRole = normalizeRole(role);
  if (!normalizedRole || !isKnownModule(moduleCode)) return [];
  return ROLE_GRANTS[normalizedRole]?.[moduleCode] || [];
}

/**
 * True only when the role, module, and action are all known and the role
 * explicitly holds the grant. Unknown input fails closed.
 */
function hasPermission(role, moduleCode, action) {
  if (!isKnownModule(moduleCode) || !isKnownAction(action)) return false;
  return grantedActions(role, moduleCode).includes(action);
}

function buildEffectivePermissions(user) {
  const role = normalizeRole(user?.role);
  const modules = {};
  for (const moduleCode of MODULE_CODES) {
    const modulePermissions = {};
    for (const action of ACTIONS) {
      modulePermissions[action] = hasPermission(role, moduleCode, action);
    }
    modules[moduleCode] = modulePermissions;
  }

  return {
    role,
    scope: {
      type: 'single-branch',
    },
    modules,
    version: PERMISSION_VERSION,
  };
}

/**
 * Express middleware that authorizes a module action from the authenticated
 * JWT claims. The client never supplies role or permission values.
 */
function authorizeModule(moduleCode, action) {
  return (req, res, next) => {
    if (!req.user || !hasPermission(req.user.role, moduleCode, action)) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    return next();
  };
}

module.exports = {
  ACTIONS,
  MODULE_CODES,
  PERMISSION_VERSION,
  ROLES,
  ROLE_GRANTS,
  buildEffectivePermissions,
  grantedActions,
  hasPermission,
  isKnownAction,
  isKnownModule,
  normalizeRole,
  authorizeModule,
};
