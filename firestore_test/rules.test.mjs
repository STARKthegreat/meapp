// Runs firestore.rules against the local emulator, with no npm packages:
//   firebase emulators:exec --only firestore --project demo-meapp \
//     "node --test firestore_test/rules.test.mjs"
import assert from 'node:assert/strict';
import { before, test } from 'node:test';

const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.ok(host, 'Run this through "firebase emulators:exec"');
const root = `http://${host}/v1/projects/demo-meapp/databases/(default)/documents`;

const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
// The emulator accepts unsigned tokens, so tests can act as any user.
const tokenFor = (uid) =>
  `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: uid,
    user_id: uid,
    aud: 'demo-meapp',
    iss: 'https://securetoken.google.com/demo-meapp',
    iat: 0,
    exp: 4102444800,
  })}.`;

const validTask = {
  task: { stringValue: 'Buy milk' },
  deadline: { timestampValue: '2027-01-01T00:00:00Z' },
  completed: { booleanValue: false },
  timestamp: { timestampValue: '2026-12-27T00:00:00Z' },
};

async function status(method, path, { uid, admin, fields } = {}) {
  const token = admin ? 'owner' : uid && tokenFor(uid);
  const response = await fetch(`${root}/${path}`, {
    method,
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    body: fields && JSON.stringify({ fields }),
  });
  await response.text();
  return response.status;
}

const aliceTask = 'users/alice/tasks/t1';

before(async () => {
  assert.equal(await status('PATCH', aliceTask, { admin: true, fields: validTask }), 200);
  assert.equal(await status('PATCH', 'tasks/old', { admin: true, fields: validTask }), 200);
});

test('a user can create, read, list, update and delete their own tasks', async () => {
  const path = 'users/alice/tasks/t2';
  const uid = 'alice';
  assert.equal(await status('PATCH', path, { uid, fields: validTask }), 200);
  assert.equal(await status('GET', path, { uid }), 200);
  assert.equal(await status('GET', 'users/alice/tasks', { uid }), 200);
  const done = { ...validTask, completed: { booleanValue: true } };
  assert.equal(await status('PATCH', path, { uid, fields: done }), 200);
  assert.equal(await status('DELETE', path, { uid }), 200);
});

for (const [who, auth] of [['another user', { uid: 'bob' }], ['a signed-out visitor', {}]]) {
  test(`${who} cannot touch someone's tasks`, async () => {
    assert.equal(await status('GET', aliceTask, auth), 403);
    assert.equal(await status('GET', 'users/alice/tasks', auth), 403);
    assert.equal(await status('PATCH', aliceTask, { ...auth, fields: validTask }), 403);
    assert.equal(await status('PATCH', 'users/alice/tasks/new', { ...auth, fields: validTask }), 403);
    assert.equal(await status('DELETE', aliceTask, auth), 403);
  });

  test(`${who} cannot use the old shared tasks`, async () => {
    assert.equal(await status('GET', 'tasks/old', auth), 403);
    assert.equal(await status('PATCH', 'tasks/new', { ...auth, fields: validTask }), 403);
    assert.equal(await status('DELETE', 'tasks/old', auth), 403);
  });
}

test('malformed tasks are rejected', async () => {
  const { deadline, ...withoutDeadline } = validTask;
  const malformed = [
    withoutDeadline,
    { ...validTask, task: { stringValue: '' } },
    { ...validTask, completed: { stringValue: 'no' } },
    { ...validTask, extra: { stringValue: 'x' } },
  ];
  for (const fields of malformed) {
    assert.equal(await status('PATCH', 'users/alice/tasks/bad', { uid: 'alice', fields }), 403);
  }
});

const str = (stringValue) => ({ stringValue });
const int = (integerValue) => ({ integerValue });
const yes = { booleanValue: true };
const now = { timestampValue: '2026-12-30T00:00:00Z' };

const habitData = {
  'days/2026-12-30': {
    valid: [{ journal: yes }, { journal: yes, focus: yes, task: yes }],
    invalid: [{}, { journal: { booleanValue: false } }, { focus: int(1) }, { xp: yes }],
  },
  'journal/2026-12-30': {
    valid: [
      { date: str('2026-12-30'), about: str('Good day') },
      { date: str('2026-12-30'), about: str(''), highlights: str('a'), quote: str('b'),
        conviction: str('c'), action: str('d'), achievements: str('e') },
    ],
    invalid: [
      { about: str('No date') },
      { date: str('2026-12-29'), about: str('Wrong date') },
      { date: str('2026-12-30'), about: int(1) },
      { date: str('2026-12-30'), about: str('x'.repeat(20001)) },
      { date: str('2026-12-30'), extra: str('x') },
    ],
  },
  'messages/m1': {
    valid: [{ text: str('Remember why'), createdAt: now }],
    invalid: [
      { text: str(''), createdAt: now },
      { text: str('x'.repeat(1001)), createdAt: now },
      { text: str('No time') },
      { text: str('Extra'), createdAt: now, extra: yes },
    ],
  },
  'settings/reminder': {
    valid: [{ hour: int(0), minute: int(0) }, { hour: int(23), minute: int(59) }],
    invalid: [{ hour: int(24), minute: int(0) }, { hour: int(7), minute: int(60) }, { hour: int(7) }],
  },
};

for (const [doc, { valid, invalid }] of Object.entries(habitData)) {
  const path = `users/alice/${doc}`;

  test(`${doc}: the owner can save valid data only`, async () => {
    for (const fields of valid) {
      assert.equal(await status('PATCH', path, { uid: 'alice', fields }), 200);
      assert.equal(await status('GET', path, { uid: 'alice' }), 200);
    }
    for (const fields of invalid) {
      assert.equal(
        await status('PATCH', path, { uid: 'alice', fields }), 403, JSON.stringify(fields).slice(0, 200));
    }
  });

  test(`${doc}: nobody else can read or change it`, async () => {
    assert.equal(await status('PATCH', path, { admin: true, fields: valid[0] }), 200);
    for (const auth of [{ uid: 'bob' }, {}]) {
      assert.equal(await status('GET', path, auth), 403);
      assert.equal(await status('GET', path.slice(0, path.lastIndexOf('/')), auth), 403);
      assert.equal(await status('PATCH', path, { ...auth, fields: valid[0] }), 403);
      assert.equal(await status('DELETE', path, auth), 403);
    }
  });
}

test('days and journal entries must be named after a date', async () => {
  const uid = 'alice';
  assert.equal(await status('PATCH', 'users/alice/days/today', { uid, fields: { task: yes } }), 403);
  assert.equal(
    await status('PATCH', 'users/alice/journal/today', { uid, fields: { date: str('today') } }), 403);
});

test('win days cannot be deleted, but journal entries and messages can', async () => {
  const uid = 'alice';
  assert.equal(await status('DELETE', 'users/alice/days/2026-12-30', { uid }), 403);
  assert.equal(await status('DELETE', 'users/alice/journal/2026-12-30', { uid }), 200);
  assert.equal(await status('DELETE', 'users/alice/messages/m1', { uid }), 200);
  assert.equal(await status('DELETE', 'users/alice/settings/reminder', { uid }), 200);
});
