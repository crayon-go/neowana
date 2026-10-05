// Synthetic profiles only. Imported by the guarded demo-emulator test runner.
import assert from 'node:assert/strict';
import { doc, getDocFromServer as getDoc, setDoc, updateDoc, deleteDoc, deleteField,
  serverTimestamp, Timestamp, writeBatch } from 'firebase/firestore';
import { db, card, uid, code, check, denied, user, invite, pair, link,
  connectBatch, disconnect, admin } from './helpers.mjs';

const metadata = (revision) => ({ profileRevision: revision, profileUpdatedAt: serverTimestamp() });
const profile = () => ({ name: 'Name', card: card(), birth: '2000-04-01', gender: 'unspecified',
  birthHour: null, lunar: true, leapMonth: true, birthTimeNeedsReview: false });
async function versionedUser() {
  const a = uid();
  await setDoc(doc(db(a), 'users', a), { ...profile(), ...metadata(1) });
  return a;
}

await check('stage3 legacy create and unversioned profile edits remain allowed', async () => {
  const a = await user(); const ref = doc(db(a), 'users', a);
  await updateDoc(ref, { birth: 'x', lunar: true, leapMonth: true });
  await setDoc(ref, { name: 'Name', card: card(), birth: '2000-01-01T00:00:00.000' });
  assert.equal('profileRevision' in (await getDoc(ref)).data(), false);
});
await check('stage3 explicit create starts at revision one with server timestamp', async () => {
  const a = await versionedUser(); const data = (await getDoc(doc(db(a), 'users', a))).data();
  assert.equal(data.profileRevision, 1);
  assert.ok(data.profileUpdatedAt instanceof Timestamp);
  assert.equal(data.leapMonth, true);
});
for (const [label, fields] of [
  ['zero revision', { ...metadata(0) }],
  ['negative revision', { ...metadata(-1) }],
  ['jump revision', { ...metadata(2) }],
  ['fraction revision', { ...metadata(1.5) }],
  ['string revision', { ...metadata('1') }],
  ['null revision', { ...metadata(null) }],
  ['boolean revision', { ...metadata(true) }],
  ['missing timestamp', { profileRevision: 1 }],
  ['timestamp without revision', { profileUpdatedAt: serverTimestamp() }],
  ['forged timestamp', { profileRevision: 1, profileUpdatedAt: Timestamp.fromMillis(0) }],
  ['future timestamp', { profileRevision: 1, profileUpdatedAt: Timestamp.fromMillis(4102444800000) }],
  ['string timestamp', { profileRevision: 1, profileUpdatedAt: 'now' }],
  ['number timestamp', { profileRevision: 1, profileUpdatedAt: 1 }],
  ['null timestamp', { profileRevision: 1, profileUpdatedAt: null }],
]) {
  await check(`stage3 create rejects ${label}`, async () => {
    const a = uid();
    await denied(() => setDoc(doc(db(a), 'users', a), { ...profile(), ...fields }));
  });
}

await check('stage3 same-profile migration introduces revision one', async () => {
  const a = await user(); const ref = doc(db(a), 'users', a);
  const before = (await getDoc(ref)).data();
  await updateDoc(ref, metadata(1));
  const { profileRevision, profileUpdatedAt, ...after } = (await getDoc(ref)).data();
  assert.equal(profileRevision, 1);
  assert.ok(profileUpdatedAt instanceof Timestamp);
  assert.deepEqual(after, before);
  await denied(() => updateDoc(ref, metadata(2)));
});
await check('stage3 minute boundaries accepted and minute-only change needs next revision', async () => {
  const a = uid(); const ref = doc(db(a), 'users', a);
  await setDoc(ref, { ...profile(), birthHour: 5, birthMinute: 0, ...metadata(1) });
  await denied(() => updateDoc(ref, { birthMinute: 59 }));
  await updateDoc(ref, { birthMinute: 59, ...metadata(2) });
  await updateDoc(ref, { birthMinute: null, ...metadata(3) });
  await updateDoc(ref, { birthHour: null, ...metadata(4) });
  assert.equal((await getDoc(ref)).data().birthMinute, null);
});
await check('stage3 changed-profile migration enforces revision and timestamp', async () => {
  const a = await user(); const ref = doc(db(a), 'users', a);
  await denied(() => updateDoc(ref, { birth: '2001-01-01', ...metadata(2) }));
  await denied(() => updateDoc(ref, { birth: '2001-01-01', profileRevision: 1 }));
  await updateDoc(ref, { birth: '2001-01-01', ...metadata(1) });
  assert.equal((await getDoc(ref)).data().profileRevision, 1);
});

const protectedChanges = [
  ['name', { name: 'New', card: card('New') }],
  ['birth', { birth: '2000-04-02' }],
  ['gender', { gender: 'female' }],
  ['birthHour', { birthHour: 23 }],
  ['lunar', { lunar: false, leapMonth: false }],
  ['leapMonth', { leapMonth: false }],
  ['birthTimeNeedsReview', { birthTimeNeedsReview: true }],
  ['birthCountry', { birthCountry: 'JP' }],
  ['card', { card: { ...card(), gan: 1 } }],
];
for (const [field, changes] of protectedChanges) {
  await check(`stage3 ${field} change requires next revision and server timestamp`, async () => {
    const a = await versionedUser(); const ref = doc(db(a), 'users', a);
    const before = (await getDoc(ref)).data();
    await denied(() => updateDoc(ref, changes));
    await denied(() => updateDoc(ref, { ...changes, profileUpdatedAt: serverTimestamp() }));
    await denied(() => updateDoc(ref, { ...changes, profileRevision: 2 }));
    assert.deepEqual((await getDoc(ref)).data(), before);
    await updateDoc(ref, { ...changes, ...metadata(2) });
    assert.equal((await getDoc(ref)).data().profileRevision, 2);
  });
  // birthCountry is absent from the base profile (Korea is never stored), so there is nothing to remove.
  if (field !== 'birthCountry') await check(`stage3 ${field} removal cannot bypass version protection`, async () => {
    const a = await versionedUser(); const ref = doc(db(a), 'users', a);
    const changes = { [field]: deleteField() };
    if (field === 'name') changes.card = deleteField();
    if (field === 'lunar') changes.leapMonth = deleteField();
    await denied(() => updateDoc(ref, changes));
    await updateDoc(ref, { ...changes, ...metadata(2) });
    assert.equal(field in (await getDoc(ref)).data(), false);
  });
}
await check('stage3 old replacement cannot discard leap month and raw birth after migration', async () => {
  const a = await user(); const ref = doc(db(a), 'users', a);
  const stale = (await getDoc(ref)).data();
  await updateDoc(ref, { ...profile(), ...metadata(1) });
  const current = (await getDoc(ref)).data();
  await denied(() => setDoc(ref, stale));
  await denied(() => setDoc(ref, { ...stale, profileRevision: 1, profileUpdatedAt: current.profileUpdatedAt }));
  await denied(() => setDoc(ref, { ...stale, birthHour: 0 }, { merge: true }));
  assert.deepEqual((await getDoc(ref)).data(), current);
});
for (const [label, fields] of [
  ['jump', metadata(4)],
  ['downgrade', metadata(1)],
  ['zero', metadata(0)],
  ['fraction', metadata(2.5)],
  ['string revision', metadata('3')],
  ['null revision', metadata(null)],
  ['revision removal', { profileRevision: deleteField(), profileUpdatedAt: serverTimestamp() }],
  ['both metadata removed', { profileRevision: deleteField(), profileUpdatedAt: deleteField() }],
  ['timestamp removal', { profileRevision: 3, profileUpdatedAt: deleteField() }],
  ['forged timestamp', { profileRevision: 3, profileUpdatedAt: Timestamp.fromMillis(0) }],
  ['string timestamp', { profileRevision: 3, profileUpdatedAt: 'now' }],
  ['number timestamp', { profileRevision: 3, profileUpdatedAt: 3 }],
  ['null timestamp', { profileRevision: 3, profileUpdatedAt: null }],
]) {
  await check(`stage3 versioned update rejects ${label}`, async () => {
    const a = await versionedUser(); const ref = doc(db(a), 'users', a);
    await updateDoc(ref, { birthHour: 1, ...metadata(2) });
    const before = (await getDoc(ref)).data();
    await denied(() => updateDoc(ref, fields));
    await denied(() => updateDoc(ref, { birthHour: 2, ...fields }));
    assert.deepEqual((await getDoc(ref)).data(), before);
  });
}
await check('stage3 metadata-only overwrite denied except initial migration', async () => {
  const a = await versionedUser(); const ref = doc(db(a), 'users', a);
  await denied(() => updateDoc(ref, { profileUpdatedAt: serverTimestamp() }));
  await denied(() => updateDoc(ref, metadata(2)));
  const legacy = await user();
  await denied(() => updateDoc(doc(db(legacy), 'users', legacy), { profileUpdatedAt: serverTimestamp() }));
});

for (const [label, fields] of [
  ['birth number', { birth: 20000101 }],
  ['birth null', { birth: null }],
  ['lunar string', { lunar: 'true' }],
  ['lunar null', { lunar: null }],
  ['leap month number', { leapMonth: 1 }],
  ['leap month null', { leapMonth: null }],
  ['solar leap month', { lunar: false, leapMonth: true }],
  ['review string', { birthTimeNeedsReview: 'false' }],
  ['review null', { birthTimeNeedsReview: null }],
  ['country unknown', { birthCountry: 'US' }],
  ['country lowercase', { birthCountry: 'jp' }],
  ['hour negative', { birthHour: -1 }],
  ['hour overflow', { birthHour: 24 }],
  ['hour fraction', { birthHour: 1.5 }],
  ['hour string', { birthHour: '0' }],
  ['hour boolean', { birthHour: false }],
  ['minute without hour', { birthMinute: 30 }],
  ['minute negative', { birthHour: 5, birthMinute: -1 }],
  ['minute overflow', { birthHour: 5, birthMinute: 60 }],
  ['minute fraction', { birthHour: 5, birthMinute: 1.5 }],
  ['minute string', { birthHour: 5, birthMinute: '30' }],
]) {
  await check(`stage3 date schema rejects ${label} on create and versioned update`, async () => {
    const a = uid(); const ref = doc(db(a), 'users', a);
    await denied(() => setDoc(ref, { ...profile(), ...fields, ...metadata(1) }));
    await setDoc(ref, { ...profile(), ...metadata(1) });
    await denied(() => updateDoc(ref, { ...fields, ...metadata(2) }));
  });
}
await check('stage3 leap month requires explicit lunar true', async () => {
  const a = uid(); const ref = doc(db(a), 'users', a);
  await denied(() => setDoc(ref, { leapMonth: true }));
  await setDoc(ref, { leapMonth: false });
  await updateDoc(ref, { lunar: true, leapMonth: true, ...metadata(1) });
  await denied(() => updateDoc(ref, { lunar: deleteField(), ...metadata(2) }));
});
await check('stage3 hour boundaries, unknown hour, old ISO and lunar raw day accepted', async () => {
  const a = await versionedUser(); const ref = doc(db(a), 'users', a);
  for (const [i, birthHour] of [0, 23, null].entries()) {
    await updateDoc(ref, { birthHour, ...metadata(i + 2) });
  }
  await updateDoc(ref, { birth: '2000-01-01T00:00:00.000', ...metadata(5) });
  // Calendar validity belongs to the client lunar engine, not Gregorian rules.
  await updateDoc(ref, { birth: '2001-02-30', ...metadata(6) });
  await updateDoc(ref, { birth: 'x', ...metadata(7) });
});
await check('stage3 malformed legacy fields require repair but never prevent safe unlink', async () => {
  const [a, b] = await pair(); const ref = doc(db(a), 'users', a);
  await admin((d) => updateDoc(doc(d, 'users', a), { birthHour: 99, lunar: 'bad' }));
  await denied(() => updateDoc(ref, { birth: '2001-01-01', ...metadata(1) }));
  await disconnect(a, b);
  await updateDoc(ref, { birthHour: null, lunar: false, ...metadata(1) });
});

await check('stage3 versioned invite pointer creation and refresh preserve metadata', async () => {
  const a = await versionedUser(); const ref = doc(db(a), 'users', a);
  const before = (await getDoc(ref)).data();
  const value = await invite(a);
  const d = db(a); const refresh = writeBatch(d);
  refresh.update(doc(d, 'users', a), { inviteCode: value });
  refresh.update(doc(d, 'inviteCodes', value), { ownerName: 'Name', ownerCard: card() });
  await refresh.commit();
  const { inviteCode, ...after } = (await getDoc(ref)).data();
  assert.equal(inviteCode, value);
  assert.deepEqual(after, before);
  await denied(() => invite(a, code()));
  await denied(() => updateDoc(ref, { inviteCode: deleteField() }));
  await deleteDoc(doc(db(a), 'inviteCodes', value));
  await invite(a, value);
});
await check('stage3 canonical root invite and counterpart sync uses new metadata atomically', async () => {
  const [a, b, value] = await pair(); const d = db(a); const ref = doc(d, 'users', a);
  await updateDoc(ref, { ...profile(), ...metadata(1) });
  const before = (await getDoc(ref)).data();
  for (const revision of [1, 2]) {
    const batch = writeBatch(d);
    batch.update(ref, { name: 'New', card: card('New'), ...metadata(revision) });
    batch.update(doc(d, 'inviteCodes', value), { ownerName: 'New', ownerCard: card('New') });
    batch.update(link(d, b, a), { name: 'New', card: card('New') });
    if (revision === 1) {
      await denied(() => batch.commit());
      assert.deepEqual((await getDoc(ref)).data(), before);
      assert.equal((await getDoc(doc(d, 'inviteCodes', value))).data().ownerName, 'Name');
      assert.equal((await getDoc(link(db(b), b, a))).data().name, 'Name');
    } else await batch.commit();
  }
  assert.equal((await getDoc(ref)).data().profileRevision, 2);
  assert.deepEqual((await getDoc(doc(d, 'inviteCodes', value))).data().ownerCard, card('New'));
  assert.deepEqual((await getDoc(link(db(b), b, a))).data().card, card('New'));
  await disconnect(a, b);
});
await check('stage3 stale invite source and stale counterpart card denied after versioned save', async () => {
  const [a, b, value] = await pair(false); const d = db(a);
  await updateDoc(doc(d, 'users', a), { ...profile(), card: { ...card(), gan: 9 }, ...metadata(1) });
  await denied(() => connectBatch(a, b, value).commit());
  await denied(() => connectBatch(a, b, value, 7, (data) => { data[2].card.gan = 9; }).commit());
  await updateDoc(doc(d, 'inviteCodes', value), { ownerCard: { ...card(), gan: 9 } });
  await denied(() => connectBatch(a, b, value).commit());
  await connectBatch(a, b, value, 7, (data) => { data[2].card.gan = 9; }).commit();
});
await check('stage3 two clients reading the same revision allow exactly one next-revision write', async () => {
  const a = await versionedUser(); const refs = [db(a), db(a)].map((d) => doc(d, 'users', a));
  const snapshots = await Promise.all(refs.map((ref) => getDoc(ref)));
  assert.deepEqual(snapshots.map((s) => s.data().profileRevision), [1, 1]);
  const results = await Promise.allSettled(refs.map((ref, i) => updateDoc(ref, {
    birthHour: i, ...metadata(snapshots[i].data().profileRevision + 1),
  })));
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal(results.find((r) => r.status === 'rejected').reason.code, 'permission-denied');
  const winner = results.findIndex((r) => r.status === 'fulfilled');
  const data = (await getDoc(refs[0])).data();
  assert.equal(data.profileRevision, 2);
  assert.equal(data.birthHour, winner);
  assert.equal(data.leapMonth, true);
  assert.equal(data.birth, profile().birth);
});
await check('stage3 version metadata cannot bypass deletion gates or root delete', async () => {
  const a = await versionedUser(); const ref = doc(db(a), 'users', a);
  await denied(() => deleteDoc(ref));
  await admin((d) => setDoc(doc(d, 'accountDeletionJobs', a), {}));
  await denied(() => updateDoc(ref, { birthHour: 1, ...metadata(2) }));
  await denied(() => invite(a));
  await admin((d) => deleteDoc(doc(d, 'users', a)));
  await denied(() => setDoc(ref, { ...profile(), ...metadata(1) }));
});
