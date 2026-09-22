// Stage-1 findings are now DENY regressions. Historical evidence: docs/AUDIT_STAGE1.md.
// Run inside emulators:exec --project demo-neowana, after test.mjs.
import assert from 'node:assert/strict';
import { collection, doc, getDocFromServer, getDocsFromServer, updateDoc, deleteDoc, writeBatch } from 'firebase/firestore';
import { db, anon, card, connId, link, check, denied, user, invite, connectBatch,
  pair, disconnect, admin, finish } from './helpers.mjs';

try {
  for (let mask = 1; mask <= 7; mask++) {
    await check(`stage1 deletion mask ${mask}: ${mask === 7 ? 'ALLOW' : 'DENY'}`, async () => {
      const [a, b] = await pair(); const c = await user();
      await connectBatch(b, c, await invite(b)).commit();
      const peerMap = collection(db(a), 'users', b, 'links');
      assert.equal((await getDocsFromServer(peerMap)).size, 2);
      if (mask === 7) {
        await disconnect(a, b);
        await denied(() => getDocsFromServer(peerMap));
        await denied(() => getDocFromServer(link(db(a), b, c)));
      } else {
        await denied(() => disconnect(a, b, mask));
        assert.equal((await getDocFromServer(doc(db(a), 'connections', connId(a, b)))).exists(), true);
        assert.equal((await getDocFromServer(link(db(a), a, b))).exists(), true);
        assert.equal((await getDocFromServer(link(db(b), b, a))).exists(), true);
        assert.equal((await getDocsFromServer(peerMap)).size, 2);
      }
    });
  }
  await check('stage1 full disconnect by redeemer', async () => {
    const [a, b] = await pair(); await disconnect(a, b, 7, b);
  });
  await check('stage1 counterpart tampering/orphan propagation DENY; safe orphan unlink ALLOW', async () => {
    const [a, b] = await pair();
    await denied(() => updateDoc(link(db(a), a, b), { name: 'Forged', card: card('Forged') }));
    await admin((d) => deleteDoc(doc(d, 'connections', connId(a, b))));
    await denied(() => updateDoc(link(db(a), a, b), { name: 'Forged' }));
    await denied(() => updateDoc(link(db(a), b, a), { name: 'Name', card: card() }));
    await disconnect(a, b, 6);
    assert.equal((await getDocFromServer(link(db(a), a, b))).exists(), false);
    assert.equal((await getDocFromServer(link(db(b), b, a))).exists(), false);
  });
  await check('stage1 forged redemption card DENY', async () => {
    const [a, b, value] = await pair(false);
    await denied(() => connectBatch(a, b, value, 7, (data) => { data[2].card.gan = 9; }).commit());
  });
  await check('stage1 outsider/anonymous deletion and mixed-batch atomicity', async () => {
    const [a, b] = await pair(); const [x, y] = await pair();
    for (const d of [db(await user()), anon()]) {
      const refs = [doc(d, 'connections', connId(a, b)), link(d, a, b), link(d, b, a)];
      for (const ref of refs) await denied(() => deleteDoc(ref));
      const batch = writeBatch(d); refs.forEach((ref) => batch.delete(ref));
      await denied(() => batch.commit());
    }
    const d = db(a); const batch = writeBatch(d);
    [doc(d, 'connections', connId(a, b)), link(d, a, b), link(d, b, a), link(d, x, y)].forEach((ref) => batch.delete(ref));
    await denied(() => batch.commit());
    assert.equal((await getDocFromServer(doc(d, 'connections', connId(a, b)))).exists(), true);
    assert.equal((await getDocFromServer(link(d, a, b))).exists(), true);
    assert.equal((await getDocFromServer(link(db(b), b, a))).exists(), true);
  });
} finally {
  await finish();
}
