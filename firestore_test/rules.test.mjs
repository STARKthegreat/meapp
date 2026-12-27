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
