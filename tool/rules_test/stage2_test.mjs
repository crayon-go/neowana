import assert from 'node:assert/strict';
import { doc, collection, query, where, getDocFromServer as getDoc, getDocsFromServer as getDocs,
  setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp, deleteField, Timestamp, runTransaction } from 'firebase/firestore';
import { db, anon, card, connId, link, uid, code, check, denied, user, invite,
  connectBatch, pair, disconnect, admin } from './helpers.mjs';

for (let mask = 1; mask <= 7; mask++) {
  await check(`creation subset ${mask}`, async () => {
    const [a, b, value] = await pair(false);
    if (mask === 7) await connectBatch(a, b, value, mask).commit();
    else {
      await denied(() => connectBatch(a, b, value, mask).commit());
      assert.equal((await getDoc(link(db(a), a, b))).exists(), false);
      assert.equal((await getDoc(link(db(b), b, a))).exists(), false);
      assert.equal((await getDocs(query(collection(db(a), 'connections'), where('uids', 'array-contains', a)))).size, 0);
    }
  });
}

const invalidCards = [
  ['null', () => null], ['array', () => []], ['string', () => 'card'],
  ['extra private field', (c) => ({ ...c, birth: 'private' })],
  ['missing key', ({ gan, ...c }) => c],
  ['name type', (c) => ({ ...c, name: 4 })],
  ['name oversized', (c) => ({ ...c, name: 'a'.repeat(13) })],
  ['gan type', (c) => ({ ...c, gan: '0' })],
  ['gan fraction', (c) => ({ ...c, gan: 0.5 })],
  ['gan negative', (c) => ({ ...c, gan: -1 })],
  ['gan oversized', (c) => ({ ...c, gan: 10 })],
  ['zhi type', (c) => ({ ...c, yearZhi: false })],
  ['zhi fraction', (c) => ({ ...c, yearZhi: 1.5 })],
  ['zhi negative', (c) => ({ ...c, yearZhi: -1 })],
  ['zhi oversized', (c) => ({ ...c, yearZhi: 12 })],
  ['elements map', (c) => ({ ...c, elements: { 0: 8 } })],
  ['elements short', (c) => ({ ...c, elements: [2, 2, 2, 2] })],
  ['elements long', (c) => ({ ...c, elements: [2, 2, 2, 1, 1, 0] })],
  ['element type', (c) => ({ ...c, elements: ['2', 2, 2, 1, 1] })],
  ['element nested map', (c) => ({ ...c, elements: [{ count: 2 }, 2, 2, 1, 1] })],
  ['element fraction', (c) => ({ ...c, elements: [1.5, 2.5, 2, 1, 1] })],
  ['element negative', (c) => ({ ...c, elements: [-1, 3, 3, 2, 1] })],
  ['element oversized', (c) => ({ ...c, elements: [9, 0, 0, 0, 0] })],
  ['sum seven', (c) => ({ ...c, elements: [2, 2, 1, 1, 1] })],
];
for (const [label, change] of invalidCards) {
  await check(`root schema: ${label}`, async () => {
    const a = await user(); await denied(() => updateDoc(doc(db(a), 'users', a), { card: change(card()) }));
  });
  await check(`mirror schema even with legacy canonical root: ${label}`, async () => {
    const [a, b, value] = await pair(false);
    // Keep the source invitation valid; corrupt the redeemer's canonical root only.
    await admin((d) => updateDoc(doc(d, 'users', b), { card: change(card()) }));
    await denied(() => connectBatch(a, b, value, 7, (data) => { data[1].card = change(card()); }).commit());
  });
  await check(`invite schema even with legacy canonical root: ${label}`, async () => {
    const a = await user(); const value = await invite(a);
    await admin((d) => updateDoc(doc(d, 'users', a), { card: change(card()) }));
    await denied(() => updateDoc(doc(db(a), 'inviteCodes', value), { ownerCard: change(card()) }));
  });
  await check(`mirror update schema with legacy canonical root: ${label}`, async () => {
    const [a, b] = await pair();
    await admin((d) => updateDoc(doc(d, 'users', b), { card: change(card()) }));
    await denied(() => updateDoc(link(db(b), a, b), { card: change(card()) }));
  });
}

for (const [label, mutate] of [
  ['counterpart card mismatch', (data) => { data[2].card.gan = 9; }],
  ['self card mismatch', (data) => { data[1].card.gan = 9; }],
  ['counterpart name mismatch', (data) => { data[2].name = 'Fake'; }],
  ['extra link field', (data) => { data[2].birth = 'private'; }],
  ['missing link field', (data) => { delete data[2].createdAt; }],
  ['old link timestamp', (data) => { data[1].createdAt = Timestamp.fromMillis(0); }],
  ['old connection timestamp', (data) => { data[0].createdAt = Timestamp.fromMillis(0); }],
  ['extra connection field', (data) => { data[0].admin = true; }],
  ['missing connection field', (data) => { delete data[0].createdAt; }],
  ['uids map', (data) => { data[0].uids = { 0: data[0].uids[0], 1: data[0].uids[1] }; }],
  ['uids size', (data) => { data[0].uids.push('extra'); }],
  ['uids number', (data) => { data[0].uids[0] = 4; }],
  ['uids unsorted', (data) => { data[0].uids.reverse(); }],
  ['uids self', (data) => { data[0].uids[0] = data[0].uids[1]; }],
]) {
  await check(`create rejects ${label}`, async () => {
    const [a, b, value] = await pair(false); await denied(() => connectBatch(a, b, value, 7, mutate).commit());
  });
}

await check('valid name/card boundaries and regular Profile merge', async () => {
  for (const name of ['', 'a'.repeat(12)]) {
    const a = await user(undefined, name);
    await updateDoc(doc(db(a), 'users', a), { card: { ...card(name), gan: 9, yearZhi: 11, elements: [0, 0, 0, 0, 6] } });
    await setDoc(doc(db(a), 'users', a), { birth: '2001-01-01', birthHour: 0, lunar: true }, { merge: true });
  }
  const a = uid(); await setDoc(doc(db(a), 'users', a), { birth: '2001-01-01' });
});
await check('root name/card mismatch denied', async () => {
  const a = await user(); await denied(() => updateDoc(doc(db(a), 'users', a), { name: 'Other' }));
});
await check('root client delete and delete/recreate bypass denied', async () => {
  const [a] = await pair(); await denied(() => deleteDoc(doc(db(a), 'users', a)));
  const d = db(a); const batch = writeBatch(d);
  batch.delete(doc(d, 'users', a)); batch.set(doc(d, 'users', a), { name: 'Name', card: card() });
  await denied(() => batch.commit());
});
await check('owner cannot edit counterpart; subject cannot forge own copy', async () => {
  const [a, b] = await pair();
  await denied(() => updateDoc(link(db(a), a, b), { name: 'Name', card: card() }));
  await denied(() => updateDoc(link(db(b), a, b), { card: { ...card(), gan: 9 } }));
  await denied(() => updateDoc(link(db(b), a, b), { createdAt: serverTimestamp() }));
  await denied(() => updateDoc(link(db(b), a, b), { card: deleteField() }));
});
await check('legacy malformed mirror cleanup allowed', async () => {
  const [a, b] = await pair();
  await admin(async (d) => { await setDoc(link(d, a, b), { old: true }); await setDoc(link(d, b, a), { card: 'bad' }); });
  await disconnect(a, b);
});
await check('missing connection denies raw get/delete but allows both orphan mirrors cleanup', async () => {
  const [a, b] = await pair();
  await admin((d) => deleteDoc(doc(d, 'connections', connId(a, b))));
  await denied(() => getDoc(doc(db(a), 'connections', connId(a, b))));
  await denied(() => disconnect(a, b));
  await denied(() => deleteDoc(doc(db(a), 'connections', connId(a, b))));
  await denied(() => disconnect(a, b, 2));
  await denied(() => disconnect(a, b, 4));
  await disconnect(a, b, 6);
  assert.equal((await getDoc(link(db(a), a, b))).exists(), false);
  assert.equal((await getDoc(link(db(b), b, a))).exists(), false);
});
for (const remaining of [2, 4]) {
  await check(`single orphan mirror ${remaining} cleanup only when opposite is absent`, async () => {
    const [a, b] = await pair();
    await admin(async (d) => {
      await deleteDoc(doc(d, 'connections', connId(a, b)));
      await deleteDoc(remaining === 2 ? link(d, b, a) : link(d, a, b));
      await setDoc(remaining === 2 ? link(d, a, b) : link(d, b, a), { card: 'legacy malformed' });
    });
    await disconnect(a, b, remaining);
    assert.equal((await getDoc(link(db(a), a, b))).exists(), false);
    assert.equal((await getDoc(link(db(b), b, a))).exists(), false);
  });
}
for (const peerState of ['active', 'missing-root', 'deletion-job']) {
  for (const connectionExists of [true, false]) {
    await check(`safe unlink transaction: peer ${peerState}, connection ${connectionExists}`, async () => {
      const [a, b] = await pair();
      await admin(async (d) => {
        if (!connectionExists) await deleteDoc(doc(d, 'connections', connId(a, b)));
        if (peerState === 'missing-root') await deleteDoc(doc(d, 'users', b));
        if (peerState === 'deletion-job') await setDoc(doc(d, 'accountDeletionJobs', b), {});
        await setDoc(link(d, a, b), { legacy: true });
        await setDoc(link(d, b, a), { card: 'malformed' });
      });
      // Neither surviving mirror may be removed while the other survives.
      for (const mask of connectionExists ? [1, 2, 3, 4, 5, 6] : [2, 4]) {
        await denied(() => disconnect(a, b, mask));
      }
      const d = db(a);
      await runTransaction(d, async (tx) => {
        assert.equal((await tx.get(link(d, a, b))).exists(), true);
        // Mobile/Web transactions cannot read queries. This is a fresh server
        // query, not a transactional read; final rules still reject stale plans.
        const candidates = await getDocs(query(collection(d, 'connections'), where('uids', 'array-contains', a)));
        const connection = candidates.docs.find((snapshot) => snapshot.id === connId(a, b));
        assert.equal(connection !== undefined, connectionExists);
        if (connection) tx.delete(connection.ref);
        tx.delete(link(d, a, b));
        tx.delete(link(d, b, a));
      });
      await admin(async (d) => {
        for (const ref of [doc(d, 'connections', connId(a, b)), link(d, a, b), link(d, b, a)]) {
          assert.equal((await getDoc(ref)).exists(), false);
        }
      });
    });
  }
}
await check('orphan cleanup never authorizes outsiders or anonymous actors', async () => {
  const [a, b] = await pair(); const outsider = await user();
  await admin((d) => deleteDoc(doc(d, 'connections', connId(a, b))));
  for (const d of [db(outsider), anon()]) {
    await denied(() => deleteDoc(link(d, a, b)));
    await denied(() => deleteDoc(link(d, b, a)));
    const batch = writeBatch(d); batch.delete(link(d, a, b)); batch.delete(link(d, b, a));
    await denied(() => batch.commit());
  }
  await admin((d) => deleteDoc(link(d, b, a)));
  await denied(() => deleteDoc(link(db(outsider), a, b)));
  await denied(() => deleteDoc(link(anon(), a, b)));
});
for (const actorState of ['missing-root', 'deletion-job']) {
  await check(`orphan cleanup denied for actor ${actorState}`, async () => {
    const [a, b] = await pair();
    await admin(async (d) => {
      await deleteDoc(doc(d, 'connections', connId(a, b)));
      if (actorState === 'missing-root') await deleteDoc(doc(d, 'users', a));
      else await setDoc(doc(d, 'accountDeletionJobs', a), {});
    });
    await denied(() => disconnect(a, b, 6));
    await admin((d) => deleteDoc(link(d, b, a)));
    await denied(() => disconnect(a, b, 2));
  });
}
await check('stale orphan cleanup cannot remove mirrors of a newly created connection', async () => {
  const [a, b, value] = await pair(false);
  assert.equal((await getDocs(query(collection(db(a), 'connections'), where('uids', 'array-contains', a)))).size, 0);
  await connectBatch(a, b, value).commit();
  await denied(() => disconnect(a, b, 6));
  assert.equal((await getDoc(link(db(a), a, b))).exists(), true);
  assert.equal((await getDoc(link(db(b), b, a))).exists(), true);
});
await check('cannot recreate mirror on existing connection', async () => {
  const [a, b] = await pair();
  await admin((d) => deleteDoc(link(d, a, b)));
  await denied(() => setDoc(link(db(b), a, b), { name: 'Name', card: card(), createdAt: serverTimestamp() }));
});
await check('cannot reuse existing mirrors to create connection', async () => {
  const [a, b, value] = await pair();
  await admin((d) => deleteDoc(doc(d, 'connections', connId(a, b))));
  await denied(() => connectBatch(a, b, value, 1).commit());
});
await check('stale invitation rejected even with current canonical mirrors', async () => {
  const [a, b, value] = await pair(false);
  await updateDoc(doc(db(a), 'users', a), { card: { ...card(), gan: 9 } });
  await denied(() => connectBatch(a, b, value, 7, (data) => { data[2].card.gan = 9; }).commit());
});
await check('missing invite get supports collision transaction', async () => {
  const a = await user(); const value = code(); const d = db(a);
  await runTransaction(d, async (tx) => {
    const root = await tx.get(doc(d, 'users', a)); assert.equal(root.exists(), true);
    const target = doc(d, 'inviteCodes', value); assert.equal((await tx.get(target)).exists(), false);
    tx.set(target, { ownerUid: a, ownerName: 'Name', ownerCard: card(), createdAt: serverTimestamp() });
    tx.update(doc(d, 'users', a), { inviteCode: value });
  });
});
await check('own-only invite list query', async () => {
  const a = await user(); await invite(a);
  assert.equal((await getDocs(query(collection(db(a), 'inviteCodes'), where('ownerUid', '==', a)))).size, 1);
  const b = await user(); await denied(() => getDocs(query(collection(db(b), 'inviteCodes'), where('ownerUid', '==', a))));
});
for (const value of ['AAAAA', 'AAAAAAA', 'AAAAAI', 'AAAAAO', 'AAAAA0', 'AAAAA1', 'aaaaaa', 'AAAAA!']) {
  await check(`invalid invite alphabet/length ${value}`, async () => { const a = await user(); await denied(() => invite(a, value)); });
}
await check('invite requires pointer and canonical fields', async () => {
  const a = await user(); const value = code();
  await denied(() => setDoc(doc(db(a), 'inviteCodes', value), { ownerUid: a, ownerName: 'Name', ownerCard: card(), createdAt: serverTimestamp() }));
  await denied(() => updateDoc(doc(db(a), 'users', a), { inviteCode: value }));
  await invite(a, value);
  await denied(() => updateDoc(doc(db(a), 'inviteCodes', value), { ownerName: 'Fake' }));
  await denied(() => updateDoc(doc(db(a), 'inviteCodes', value), { createdAt: serverTimestamp() }));
  await denied(() => updateDoc(doc(db(a), 'inviteCodes', value), { extra: true }));
});
await check('concurrent duplicate invite attempts: exactly one pointer wins', async () => {
  const a = await user(); const values = [code(), code()];
  const results = await Promise.allSettled(values.map((value) => invite(a, value)));
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  const rejected = results.find((r) => r.status === 'rejected'); assert.equal(rejected.reason.code, 'permission-denied');
  const winner = (await getDoc(doc(db(a), 'users', a))).data().inviteCode;
  const docs = await getDocs(query(collection(db(a), 'inviteCodes'), where('ownerUid', '==', a)));
  assert.deepEqual(docs.docs.map((d) => d.id), [winner]);
  await denied(() => updateDoc(doc(db(a), 'users', a), { inviteCode: deleteField() }));
  await denied(() => invite(a, code()));
});
await check('two invites in one batch denied', async () => {
  const a = await user(); const d = db(a); const values = [code(), code()]; const batch = writeBatch(d);
  batch.update(doc(d, 'users', a), { inviteCode: values[0] });
  for (const value of values) batch.set(doc(d, 'inviteCodes', value), { ownerUid: a, ownerName: 'Name', ownerCard: card(), createdAt: serverTimestamp() });
  await denied(() => batch.commit());
});
await check('active invite delete allowed; pointer still immutable; profile merge works', async () => {
  const a = await user(); const value = await invite(a);
  await deleteDoc(doc(db(a), 'inviteCodes', value));
  await setDoc(doc(db(a), 'users', a), { birth: '2001-01-01' }, { merge: true });
  await denied(() => invite(a, code()));
  await invite(a, value);
});

await check('jobs have no client get/list/create/update/delete access', async () => {
  const a = await user(); const d = db(a); const ref = doc(d, 'accountDeletionJobs', a);
  await denied(() => getDoc(ref)); await denied(() => setDoc(ref, { status: 'pending' }));
  await admin((d) => setDoc(doc(d, 'accountDeletionJobs', a), { status: 'pending' }));
  await denied(() => getDoc(ref)); await denied(() => getDocs(collection(d, 'accountDeletionJobs')));
  await denied(() => updateDoc(ref, { status: 'done' })); await denied(() => deleteDoc(ref));
});
for (const deletingParty of [0, 1]) {
  await check(`deletion job endpoint ${deletingParty} blocks actor access but permits active peer unlink`, async () => {
    const [a, b, value] = await pair(); const target = [a, b][deletingParty]; const d = db(target);
    const contact = doc(d, 'users', target, 'contacts', 'x'); await setDoc(contact, { name: 'Contact' });
    await admin((d) => setDoc(doc(d, 'accountDeletionJobs', target), { status: 'pending' }));
    await denied(() => updateDoc(doc(d, 'users', target), { birth: 'new' }));
    await denied(() => setDoc(doc(d, 'users', target, 'contacts', 'new'), { name: 'New' }));
    await denied(() => updateDoc(contact, { name: 'New' })); await denied(() => deleteDoc(contact));
    await getDoc(contact); await getDoc(doc(d, 'users', target));
    await denied(() => getDocs(collection(d, 'users', target, 'links')));
    await denied(() => getDocs(collection(d, 'users', target === a ? b : a, 'links')));
    await denied(() => getDocs(collection(db(target === a ? b : a), 'users', target, 'links')));
    await denied(() => getDoc(doc(db(b), 'inviteCodes', value)));
    await denied(() => getDoc(doc(d, 'inviteCodes', code())));
    await denied(() => getDocs(query(collection(d, 'inviteCodes'), where('ownerUid', '==', target))));
    await denied(() => getDocs(query(collection(d, 'connections'), where('uids', 'array-contains', target))));
    await denied(() => disconnect(a, b, 7, target));
    await denied(() => updateDoc(link(db(a), b, a), { name: 'Name', card: card() }));
    await denied(() => updateDoc(link(db(b), a, b), { name: 'Name', card: card() }));
    if (target === a) {
      await denied(() => updateDoc(doc(d, 'inviteCodes', value), { ownerName: 'Name', ownerCard: card() }));
      await denied(() => deleteDoc(doc(d, 'inviteCodes', value)));
    }
    await denied(() => invite(target, code()));
    await disconnect(a, b, 7, target === a ? b : a);
    await admin((d) => deleteDoc(doc(d, 'users', target)));
    await denied(() => user(target));
  });
  await check(`deletion job endpoint ${deletingParty} blocks redemption`, async () => {
    const [a, b, value] = await pair(false);
    await admin((d) => setDoc(doc(d, 'accountDeletionJobs', [a, b][deletingParty]), {}));
    await denied(() => connectBatch(a, b, value).commit());
  });
}
await check('same-batch job manipulation cannot bypass gate', async () => {
  const a = await user(); await admin((d) => setDoc(doc(d, 'accountDeletionJobs', a), {}));
  const d = db(a); const batch = writeBatch(d);
  batch.delete(doc(d, 'accountDeletionJobs', a)); batch.update(doc(d, 'users', a), { birth: 'new' });
  await denied(() => batch.commit());
});
await check('missing active root blocks graph and invite reads/writes', async () => {
  const a = uid();
  await denied(() => getDoc(doc(db(a), 'inviteCodes', code())));
  await denied(() => setDoc(doc(db(a), 'users', a, 'contacts', 'x'), {}));
  const [b, c, value] = await pair(false);
  await admin((d) => deleteDoc(doc(d, 'users', b)));
  await denied(() => getDoc(doc(db(c), 'inviteCodes', value)));
  await denied(() => connectBatch(b, c, value).commit());
});
await check('1-depth list remains path-only while subject deletion cleanup is pending', async () => {
  const [a, b] = await pair(); const c = await user(); await connectBatch(b, c, await invite(b)).commit();
  await admin((d) => setDoc(doc(d, 'accountDeletionJobs', c), {}));
  const map = await getDocs(collection(db(a), 'users', b, 'links'));
  assert.equal(map.size, 2); assert.ok(map.docs.some((d) => d.id === c));
  await admin((d) => deleteDoc(doc(d, 'users', c)));
  assert.equal((await getDocs(collection(db(a), 'users', b, 'links'))).size, 2);
});
