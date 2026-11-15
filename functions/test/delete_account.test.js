const {test, beforeEach, afterEach} = require('node:test');
const assert = require('node:assert/strict');
process.env.GCLOUD_PROJECT = 'textbooks-account-tests';
const {deleteMyAccount} = require('../lib/index');
const {getFirestore} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const db = getFirestore();
let queries, writes, deleted, failWrite;
beforeEach((t) => {
  queries = []; writes = []; deleted = []; failWrite = false;
  t.mock.method(db, 'collectionGroup', (group) => ({where: (field, op, uid) => {
    queries.push([group, field, op, uid]);
    return {get: async () => ({docs: [{ref: `${group}/${uid}`} ]})};
  }}));
  t.mock.method(db, 'collection', (group) => ({where: (field, op, uid) => {
    queries.push([group, field, op, uid]);
    return {get: async () => ({docs: [{ref: 'rooms/hosted'}]})};
  }}));
  t.mock.method(db, 'bulkWriter', () => ({
    delete: (ref) => {writes.push(['delete', ref]); return failWrite ? Promise.reject(new Error('unavailable')) : Promise.resolve();},
    update: (ref, data) => {writes.push(['update', ref, data]); return Promise.resolve();},
    onWriteError: () => {}, close: async () => {},
  }));
  t.mock.method(getAuth(), 'deleteUser', async (uid) => {deleted.push(uid);});
});
afterEach((t) => t.mock.restoreAll());
const request = (age = 0) => ({auth: {uid: 'caller', token: {auth_time: Date.now()/1000-age}}, data: {uid: 'someone-else'}});
test('rejects unauthenticated callers before accessing account data', async () => {
  await assert.rejects(deleteMyAccount.run({data: {uid: 'victim'}}), {code: 'unauthenticated'});
  assert.deepEqual(queries, []);
});
test('requires recent authentication', async () => {
  await assert.rejects(deleteMyAccount.run(request(301)), {code: 'unauthenticated'});
  assert.deepEqual(writes, []);
});
test('ignores supplied target uid and erases only the authenticated caller', async () => {
  await deleteMyAccount.run(request());
  assert.ok(queries.every((q) => q[3] === 'caller'));
  assert.deepEqual(deleted, ['caller']);
  assert.ok(writes.some((w) => w[1] === 'players/caller'));
  assert.ok(writes.some((w) => w[1] === 'submissions/caller'));
  assert.ok(writes.some((w) => w[2]?.hostUid === '' && w[2]?.status === 'cancelled'));
});
test('keeps the auth account when data cleanup fails so deletion can be retried', async () => {
  failWrite = true;
  await assert.rejects(deleteMyAccount.run(request()), {code: 'internal'});
  assert.deepEqual(deleted, []);
});
