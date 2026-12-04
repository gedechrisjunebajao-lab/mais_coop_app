const test = require('node:test');
const assert = require('node:assert/strict');
const {
  ACTIONS,
  MODULE_CODES,
  PERMISSION_VERSION,
  ROLES,
  authorizeModule,
  buildEffectivePermissions,
  hasPermission,
} = require('../src/modules/auth/permissions');

function permits(role, moduleCode, action) {
  return hasPermission(role, moduleCode, action);
}

function grantedActions(role, moduleCode) {
  return ACTIONS.filter((action) => permits(role, moduleCode, action));
}

test('permissions expose all fifteen modules and canonical actions', () => {
  const permissions = buildEffectivePermissions({ role: 'cashier' });
  assert.equal(permissions.role, 'cashier');
  assert.equal(permissions.version, PERMISSION_VERSION);
  assert.deepEqual(permissions.scope, { type: 'single-branch' });
  assert.deepEqual(Object.keys(permissions.modules).sort(), [...MODULE_CODES].sort());
  for (const moduleCode of MODULE_CODES) {
    assert.deepEqual(
      Object.keys(permissions.modules[moduleCode]).sort(),
      [...ACTIONS].sort(),
    );
  }
});

test('loan officer grants match the cooperative workflow', () => {
  assert.equal(permits('loanOfficer', '02', 'edit'), true);
  assert.equal(permits('loanOfficer', '07', 'edit'), true);
  assert.equal(permits('loanOfficer', '15', 'edit'), true);
  assert.equal(permits('loanOfficer', '05', 'view'), false);
  assert.equal(permits('loanOfficer', '03', 'create'), false);
});

test('cashier encodes treasury records but cannot touch the journal', () => {
  assert.equal(permits('cashier', '03', 'create'), true);
  assert.equal(permits('cashier', '03', 'edit'), true);
  assert.equal(permits('cashier', '04', 'create'), true);
  assert.equal(permits('cashier', '11', 'post'), true);
  assert.equal(permits('cashier', '05', 'view'), false);
  assert.equal(permits('cashier', '05', 'approve'), false);
  assert.equal(permits('cashier', '05', 'post'), false);
});

test('bookkeeper verifies but cannot self-approve or post', () => {
  assert.equal(permits('bookkeepingOfficer', '05', 'verify'), true);
  assert.equal(permits('bookkeepingOfficer', '05', 'approve'), false);
  assert.equal(permits('bookkeepingOfficer', '05', 'post'), false);
  assert.equal(permits('bookkeepingOfficer', '10', 'reconcile'), true);
  assert.equal(permits('bookkeepingOfficer', '10', 'approve'), false);
  assert.equal(permits('bookkeepingOfficer', '03', 'verify'), true);
});

test('accounting officer approves and posts without cashier encoding', () => {
  assert.equal(permits('accountingOfficer', '05', 'approve'), true);
  assert.equal(permits('accountingOfficer', '05', 'post'), true);
  assert.equal(permits('accountingOfficer', '05', 'verify'), false);
  assert.equal(permits('accountingOfficer', '03', 'create'), false);
  assert.equal(permits('accountingOfficer', '10', 'approve'), true);
});

test('accounting officer cannot override IT or unrelated module authority', () => {
  assert.equal(permits('accountingOfficer', '07', 'edit'), false);
  assert.equal(permits('accountingOfficer', '11', 'post'), false);
  assert.equal(permits('accountingOfficer', '04', 'create'), false);
});

test('M10 bank reconciliation grants preserve preparer-reviewer segregation', () => {
  assert.equal(permits('bookkeepingOfficer', '10', 'view'), true);
  assert.equal(permits('bookkeepingOfficer', '10', 'reconcile'), true);
  assert.equal(permits('bookkeepingOfficer', '10', 'verify'), true);
  assert.equal(permits('bookkeepingOfficer', '10', 'approve'), false);
  assert.equal(permits('accountingOfficer', '10', 'view'), true);
  assert.equal(permits('accountingOfficer', '10', 'approve'), true);
  assert.equal(permits('accountingOfficer', '10', 'reconcile'), false);
  assert.equal(permits('accountingOfficer', '05', 'administer'), true);
  for (const role of ['headAdmin', 'itAdmin', 'member', 'loanOfficer', 'cashier']) {
    for (const action of ACTIONS) {
      assert.equal(permits(role, '10', action), false);
    }
  }
});

test('M11 grants separate repayment entry, posting, and reversal review', () => {
  assert.deepEqual(
    grantedActions('loanOfficer', '11'),
    ['view', 'create'],
  );
  assert.deepEqual(
    grantedActions('cashier', '11'),
    ['view', 'edit', 'post'],
  );
  assert.deepEqual(
    grantedActions('accountingOfficer', '11'),
    ['view', 'approve'],
  );
  for (const role of ['bookkeepingOfficer', 'headAdmin', 'itAdmin', 'member']) {
    assert.deepEqual(grantedActions(role, '11'), []);
  }
});

test('MDEX view is limited to Accounting Officer and Head Admin', () => {
  assert.equal(permits('accountingOfficer', '09', 'view'), true);
  assert.equal(permits('headAdmin', '09', 'view'), true);
  for (const role of ['member', 'loanOfficer', 'bookkeepingOfficer', 'cashier', 'itAdmin']) {
    assert.equal(permits(role, '09', 'view'), false);
  }
  for (const action of ACTIONS.filter((action) => action !== 'view')) {
    assert.equal(permits('accountingOfficer', '09', action), false);
    assert.equal(permits('headAdmin', '09', action), false);
  }
});

test('M12 grants are Accounting Officer view/generate/export and Head Admin view only', () => {
  assert.deepEqual(grantedActions('accountingOfficer', '12'), ['view', 'generate', 'export']);
  assert.deepEqual(grantedActions('headAdmin', '12'), ['view']);
  for (const role of ['member', 'loanOfficer', 'bookkeepingOfficer', 'cashier', 'itAdmin']) {
    assert.deepEqual(grantedActions(role, '12'), []);
  }
});

test('M13 grants remain limited to the existing Bookkeeping, Accounting, and Head Admin roles', () => {
  assert.deepEqual(grantedActions('bookkeepingOfficer', '13'), ['view', 'verify', 'reconcile']);
  assert.deepEqual(grantedActions('accountingOfficer', '13'), ['view', 'approve']);
  assert.deepEqual(grantedActions('headAdmin', '13'), ['view']);
  for (const role of ['member', 'loanOfficer', 'cashier', 'itAdmin']) {
    assert.deepEqual(grantedActions(role, '13'), []);
  }
});

test('M14 grants remain Accounting Officer view/generate/verify and Head Admin view only', () => {
  assert.deepEqual(
    grantedActions('accountingOfficer', '14'),
    ['view', 'verify', 'generate'],
  );
  assert.deepEqual(grantedActions('headAdmin', '14'), ['view']);
  for (const role of ['member', 'loanOfficer', 'bookkeepingOfficer', 'cashier', 'itAdmin']) {
    assert.deepEqual(grantedActions(role, '14'), []);
  }
});

test('head admin cannot encode daily cashier vouchers', () => {
  assert.equal(permits('headAdmin', '15', 'approve'), true);
  assert.equal(permits('headAdmin', '03', 'view'), false);
  assert.equal(permits('headAdmin', '03', 'create'), false);
  assert.equal(permits('headAdmin', '05', 'post'), false);
});

test('IT admin has zero financial grants', () => {
  const permissions = buildEffectivePermissions({ role: 'itAdmin' });
  assert.equal(permissions.role, 'itAdmin');
  for (const moduleCode of MODULE_CODES) {
    for (const action of ACTIONS) {
      assert.equal(
        permissions.modules[moduleCode][action],
        false,
        `itAdmin must not hold ${moduleCode}/${action}`,
      );
    }
  }
});

test('member and employee sessions have no staff module grants', () => {
  for (const role of ['member', 'employee']) {
    const permissions = buildEffectivePermissions({ role });
    for (const moduleCode of MODULE_CODES) {
      for (const action of ACTIONS) {
        assert.equal(permissions.modules[moduleCode][action], false);
      }
    }
  }
});

test('unknown roles and unknown actions fail closed', () => {
  const unknown = buildEffectivePermissions({ role: 'superAdmin' });
  assert.equal(unknown.role, null);
  for (const moduleCode of MODULE_CODES) {
    for (const action of ACTIONS) {
      assert.equal(unknown.modules[moduleCode][action], false);
    }
  }
  assert.equal(permits('cashier', '99', 'view'), false);
  assert.equal(permits('cashier', '03', 'release'), false);
  assert.equal(permits(null, '03', 'view'), false);
});

test('permission version is stable', () => {
  assert.equal(PERMISSION_VERSION, 1);
  assert.deepEqual(
    buildEffectivePermissions({ role: 'headAdmin' }).modules,
    buildEffectivePermissions({ role: 'headAdmin' }).modules,
  );
});

test('normal and staging sessions share identical role grants', () => {
  for (const role of ROLES) {
    assert.deepEqual(
      buildEffectivePermissions({ role, staging: true }).modules,
      buildEffectivePermissions({ role }).modules,
    );
  }
});

test('authorizeModule denies missing, unknown, and unauthorized roles', () => {
  function run(user, moduleCode, action) {
    return new Promise((resolve) => {
      const req = { user };
      const res = {
        statusCode: 200,
        body: null,
        status(code) {
          this.statusCode = code;
          return this;
        },
        json(body) {
          this.body = body;
          resolve({ status: this.statusCode, body });
        },
      };
      authorizeModule(moduleCode, action)(req, res, () => resolve({
        status: 200,
        body: null,
      }));
    });
  }

  return (async () => {
    assert.equal((await run({ role: 'cashier' }, '03', 'create')).status, 200);
    assert.equal((await run({ role: 'headAdmin' }, '03', 'create')).status, 403);
    assert.equal((await run({ role: 'bookkeepingOfficer' }, '05', 'approve')).status, 403);
    assert.equal((await run({ role: 'itAdmin' }, '05', 'post')).status, 403);
    assert.equal((await run(null, '03', 'create')).status, 403);
    assert.equal((await run({ role: 'cashier' }, '99', 'create')).status, 403);
    assert.equal((await run({ role: 'cashier' }, '03', 'release')).status, 403);
  })();
});

test('authorizeModule ignores client-supplied permission claims', async () => {
  function run(user, moduleCode, action) {
    return new Promise((resolve) => {
      const req = {
        user,
        body: {
          role: 'headAdmin',
          permissions: { '03': { create: true } },
          modules: { '03': { create: true } },
        },
      };
      const res = {
        statusCode: 200,
        status(code) {
          this.statusCode = code;
          return this;
        },
        json() {
          resolve(this.statusCode);
        },
      };
      authorizeModule(moduleCode, action)(req, res, () => resolve(200));
    });
  }

  assert.equal(await run({ role: 'cashier', permissions: {} }, '03', 'create'), 200);
  assert.equal(
    await run({
      role: 'cashier',
      body: { permissions: { '05': { post: true } } },
    }, '05', 'post'),
    403,
  );
  assert.equal(
    await run({
      role: 'itAdmin',
      permissions: { '05': { post: true } },
      modules: { '05': { post: true } },
    }, '05', 'post'),
    403,
  );
});
