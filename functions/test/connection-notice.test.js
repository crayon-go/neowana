import test from 'node:test';
import assert from 'node:assert/strict';
import { createConnectionNotice, noticeCopy } from '../src/connection-notice.js';
import { FakeFirestore } from './fakes.js';

class FakeMessaging {
  constructor() { this.sent = []; this.errors = {}; }
  async sendEachForMulticast(message) {
    this.sent.push(structuredClone(message));
    const responses = message.tokens.map((t) => this.errors[t]
      ? { success: false, error: { code: this.errors[t] } } : { success: true });
    return { responses, successCount: responses.filter((r) => r.success).length };
  }
}

function fixture() {
  const db = new FakeFirestore();
  const messaging = new FakeMessaging();
  db.seed('users/owner', { inviteCode: 'ABCDEF' });
  db.seed('users/friend', { inviteCode: 'ZZZZZZ' });
  db.seed('inviteCodes/ABCDEF', { ownerUid: 'owner' });
  db.seed('users/owner/links/friend', { name: '민지' });
  db.seed('users/friend/links/owner', { name: '지수' });
  db.seed('pushTokens/owner', { tokens: ['a', 'b'] });
  db.seed('pushTokens/friend', { tokens: ['f'] });
  const notify = createConnectionNotice({ db, messaging });
  const connection = { uids: ['friend', 'owner'], inviteCode: 'ABCDEF' };
  return { db, messaging, notify, connection };
}

test('only the invite owner gets the push, naming the friend who connected', async () => {
  const f = fixture();
  assert.equal(await f.notify(f.connection), 'sent');
  assert.equal(f.messaging.sent.length, 1);
  const [message] = f.messaging.sent;
  assert.deepEqual(message.tokens, ['a', 'b']);
  assert.deepEqual(message.notification, noticeCopy('민지'));
  assert.match(message.notification.body, /^민지님이 내 초대로 연결했어요/);
  assert.equal(message.android.notification.channelId, 'connections');
  assert.deepEqual(message.data, { type: 'connection' });
});

test('a Japanese inviter gets the push in Japanese', async () => {
  const f = fixture();
  f.db.seed('pushTokens/owner', { tokens: ['a'], lang: 'ja' });
  assert.equal(await f.notify(f.connection), 'sent');
  const [message] = f.messaging.sent;
  assert.deepEqual(message.notification, noticeCopy('민지', 'ja'));
  assert.match(message.notification.body, /^민지さんがあなたの招待でつながりました/);
  assert.equal(noticeCopy('x', 'fr').title, '새 인연이 연결됐어요');
});

test('a rotated code still finds the owner through the profile', async () => {
  const f = fixture();
  f.db.documents.delete('inviteCodes/ABCDEF');
  assert.equal(await f.notify(f.connection), 'sent');
  assert.deepEqual(f.messaging.sent[0].tokens, ['a', 'b']);
  f.db.seed('users/owner', { inviteCode: 'NEWONE' });
  assert.equal(await f.notify(f.connection), 'no-inviter');
  assert.equal(f.messaging.sent.length, 1);
});

test('an owner outside the connection is never notified', async () => {
  const f = fixture();
  f.db.seed('inviteCodes/ABCDEF', { ownerUid: 'stranger' });
  f.db.seed('users/owner', {});
  assert.equal(await f.notify(f.connection), 'no-inviter');
  assert.equal(f.messaging.sent.length, 0);
});

test('deleting, missing, or token-less owners are skipped', async () => {
  const f = fixture();
  f.db.seed('accountDeletionJobs/owner', { status: 'pending' });
  assert.equal(await f.notify(f.connection), 'inactive');
  f.db.documents.delete('accountDeletionJobs/owner');
  f.db.seed('pushTokens/owner', { tokens: [] });
  assert.equal(await f.notify(f.connection), 'no-tokens');
  f.db.documents.delete('pushTokens/owner');
  assert.equal(await f.notify(f.connection), 'no-tokens');
  assert.equal(f.messaging.sent.length, 0);
});

test('malformed connection data sends nothing', async () => {
  const f = fixture();
  for (const data of [undefined, {}, { uids: ['owner'], inviteCode: 'ABCDEF' },
    { uids: ['owner', 'owner'], inviteCode: 'ABCDEF' }, { uids: ['friend', 'owner'] },
    { uids: ['friend', 7], inviteCode: 'ABCDEF' }]) {
    assert.equal(await f.notify(data), 'invalid');
  }
  assert.equal(f.messaging.sent.length, 0);
});

test('a missing or oversized name falls back to a generic word', async () => {
  const f = fixture();
  f.db.seed('users/owner/links/friend', { name: '가'.repeat(13) });
  await f.notify(f.connection);
  f.db.documents.delete('users/owner/links/friend');
  await f.notify(f.connection);
  assert.deepEqual(f.messaging.sent.map((m) => m.notification.body.split('님')[0]), ['친구', '친구']);
});

test('dead tokens are dropped, other failures are kept', async () => {
  const f = fixture();
  f.db.seed('pushTokens/owner', { tokens: ['a', 'b', 'c', 'a', 42] });
  f.messaging.errors = { a: 'messaging/registration-token-not-registered',
    b: 'messaging/internal-error', c: 'messaging/invalid-registration-token' };
  assert.equal(await f.notify(f.connection), 'failed');
  assert.deepEqual(f.messaging.sent[0].tokens, ['a', 'b', 'c']);
  assert.deepEqual(f.db.data('pushTokens/owner').tokens, ['b', 42]);
  assert.deepEqual(f.db.data('pushTokens/friend').tokens, ['f']);
});
