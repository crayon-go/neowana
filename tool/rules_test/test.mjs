// Baseline behavior plus security regressions. Emulator guard is in helpers.
import assert from 'node:assert/strict';
import { doc, getDocFromServer as getDoc, getDocsFromServer as getDocs, setDoc, updateDoc,
  collection, query, where, writeBatch, serverTimestamp } from 'firebase/firestore';
import { db, anon, card, connId, link, uid, code, check, denied, user, invite,
  connectBatch, disconnect, finish } from './helpers.mjs';

try {
  const a = uid(); const b = await user(); const c = await user();
  await check('own missing signup get', () => getDoc(doc(db(a), 'users', a)));
  await check('own profile write', () => user(a));
  await check('other profile read denied', () => denied(() => getDoc(doc(db(b), 'users', a))));
  await check('anonymous read denied', () => denied(() => getDoc(doc(anon(), 'users', a))));
  await check('own contact write', () => setDoc(doc(db(a), 'users', a, 'contacts', 'x'), { name: 'Contact', birth: 'x' }));
  await check('other contact read denied', () => denied(() => getDoc(doc(db(b), 'users', a, 'contacts', 'x'))));
  const value = code();
  await check('own invite + pointer batch', () => invite(a, value));
  await check('forged invite owner denied', () => denied(() => setDoc(doc(db(b), 'inviteCodes', code()), { ownerUid: a, ownerName: 'Name', ownerCard: card(), createdAt: serverTimestamp() })));
  await check('active invite get', () => getDoc(doc(db(b), 'inviteCodes', value)));
  await check('global invite enumeration denied', () => denied(() => getDocs(collection(db(b), 'inviteCodes'))));
  await check('canonical invite update', () => updateDoc(doc(db(a), 'inviteCodes', value), { ownerName: 'Name', ownerCard: card() }));
  await check('invite owner immutable', () => denied(() => updateDoc(doc(db(a), 'inviteCodes', value), { ownerUid: b })));
  await check('other invite update denied', () => denied(() => updateDoc(doc(db(b), 'inviteCodes', value), { ownerName: 'X' })));
  await check('atomic redemption', () => connectBatch(a, b, value).commit());
  await check('own code redemption denied', () => denied(() => connectBatch(a, c, value, 7, () => {}, a).commit()));
  await check('invite owner outside membership denied', async () => { const d = await user(); await denied(() => connectBatch(c, d, value).commit()); });
  await check('missing invite denied', () => denied(() => connectBatch(a, c, 'ZZZZZZ').commit()));
  await check('unsorted document id denied', () => denied(() => setDoc(doc(db(b), 'connections', `${b}_zz_${a}`), { uids: [a, b].sort(), inviteCode: value, createdAt: serverTimestamp() })));
  await check('standalone mirror denied', () => denied(() => setDoc(link(db(c), c, a), { name: 'Name', card: card(), createdAt: serverTimestamp() })));
  const bCode = await invite(b); await connectBatch(b, c, bCode).commit();
  await check('own links list', () => getDocs(collection(db(a), 'users', a, 'links')));
  await check('1-depth real list query', async () => { assert.equal((await getDocs(collection(db(c), 'users', b, 'links'))).size, 2); });
  await check('2-depth denied', () => denied(() => getDocs(collection(db(c), 'users', a, 'links'))));
  await check('unrelated map denied', async () => { const d = await user(); await denied(() => getDocs(collection(db(d), 'users', a, 'links'))); });
  await check('canonical self propagation with root update', async () => {
    const d = db(b); const batch = writeBatch(d);
    batch.update(doc(d, 'users', b), { name: 'New', card: card('New') });
    batch.update(link(d, a, b), { name: 'New', card: card('New') });
    batch.update(doc(d, 'inviteCodes', bCode), { ownerName: 'New', ownerCard: card('New') });
    await batch.commit();
  });
  await check('extra mirror field denied', () => denied(() => updateDoc(link(db(b), a, b), { hacked: true })));
  await check('third party mirror update denied', () => denied(() => updateDoc(link(db(c), a, b), { name: 'X' })));
  await check('own connections array-contains query', () => getDocs(query(collection(db(a), 'connections'), where('uids', 'array-contains', a))));
  await check('other connections query denied', () => denied(() => getDocs(query(collection(db(c), 'connections'), where('uids', 'array-contains', a)))));
  await check('connection immutable', () => denied(() => updateDoc(doc(db(a), 'connections', connId(a, b)), { inviteCode: 'ZZZZZZ' })));
  await check('triple disconnect', () => disconnect(a, b));
  await check('map denied after disconnect', () => denied(() => getDocs(collection(db(b), 'users', a, 'links'))));
  await import('./stage2_test.mjs');
  await import('./stage3_test.mjs');
  await import('./stage7_push_test.mjs');
} finally {
  await finish();
}
