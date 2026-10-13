// Standalone, guarded demo-neowana:18080 suite. Synthetic data only.
import assert from 'node:assert/strict';
import { doc, collection, getDocFromServer as getDoc, getDocsFromServer as getDocs,
  setDoc, updateDoc, deleteDoc, deleteField, serverTimestamp, Timestamp, GeoPoint, runTransaction } from 'firebase/firestore';
import { db, anon, uid, user, admin, check, denied, finish } from './helpers.mjs';

const profile = { name: 'Contact', birth: '1990-01-01T00:00:00.000', gender: 'unspecified',
  birthHour: null, lunar: false, leapMonth: false, birthTimeNeedsReview: false };
const active = (id, version = 1, mutationId = 'create') => ({ ...profile,
  contactVersion: version, mutationId, creationId: id, contactDeleted: false });
const marker = (creationId, version = 1) => ({ contactVersion: version,
  mutationId: 'remove', creationId, contactDeleted: true, deletedAt: serverTimestamp() });
async function contact(data) {
  const owner = await user();
  const ref = doc(db(owner), 'users', owner, 'contacts', 'stable');
  if (data !== undefined) await setDoc(ref, data);
  return [owner, ref];
}

try {
  await check('stage6 legacy fixture create/read still supported', async () => {
    const [owner, ref] = await contact({ name: 'Contact', birth: 'x' });
    assert.equal((await getDoc(ref)).data().birth, 'x');
    assert.equal((await getDocs(collection(db(owner), 'users', owner, 'contacts'))).size, 1);
  });
  await check('stage6 metadata create starts version one and owner-only read', async () => {
    const [owner, ref] = await contact(active('stable'));
    assert.equal((await getDoc(ref)).data().contactVersion, 1);
    const other = await user();
    await denied(() => getDoc(doc(db(other), ref.path)));
    await denied(() => getDocs(collection(db(other), 'users', owner, 'contacts')));
    await denied(() => getDoc(doc(anon(), ref.path)));
    await denied(() => setDoc(doc(db(other), ref.path), active('stable', 2, 'foreign')));
  });
  for (const [label, fields] of [
    ['zero', { contactVersion: 0 }], ['jump', { contactVersion: 2 }],
    ['fraction', { contactVersion: 1.5 }], ['string version', { contactVersion: '1' }],
    ['null mutation', { mutationId: null }], ['empty mutation', { mutationId: '' }],
    ['wrong creation id', { creationId: 'other' }], ['null active creation id', { creationId: null }],
    ['partial metadata', { mutationId: 'partial' }],
    ['string deleted', { contactDeleted: 'false' }],
    ['active deletedAt', { deletedAt: serverTimestamp() }],
    ['invalid gender', { gender: 'invalid' }], ['invalid name', { name: 12 }],
    ['invalid birth type', { birth: 19900101 }], ['invalid hour', { birthHour: 24 }], ['minute without hour', { birthMinute: 10 }],
    ['invalid lunar type', { lunar: 'true' }], ['solar leap', { leapMonth: true }],
  ]) {
    await check(`stage6 create rejects ${label}`, async () => {
      const [, ref] = await contact();
      await denied(() => setDoc(ref, label === 'partial metadata' ? { ...profile, ...fields } : { ...active('stable'), ...fields }));
    });
  }
  await check('stage6 legacy upgrade requires CAS metadata; preserves unknown fields', async () => {
    const [, ref] = await contact({ ...profile, unknownBackup: { private: 'value' } });
    await denied(() => updateDoc(ref, { name: 'Changed' }));
    await updateDoc(ref, { name: 'Changed', contactVersion: 1, mutationId: 'upgrade', creationId: null, contactDeleted: false });
    assert.deepEqual((await getDoc(ref)).data().unknownBackup, { private: 'value' });
    await denied(() => setDoc(ref, profile));
  });
  await check('stage6 active update increments once and preserves original creation id', async () => {
    const [, ref] = await contact(active('stable'));
    await updateDoc(ref, { name: 'Changed', contactVersion: 2, mutationId: 'edit' });
    assert.equal((await getDoc(ref)).data().creationId, 'stable');
    await denied(() => updateDoc(ref, { name: 'Stale', contactVersion: 2, mutationId: 'stale' }));
    await denied(() => updateDoc(ref, { contactVersion: 3, mutationId: 'same-create', creationId: null }));
    await denied(() => updateDoc(ref, { contactVersion: 3, mutationId: 'edit' }));
    await denied(() => updateDoc(ref, { contactVersion: 4, mutationId: 'jump' }));
    await denied(() => setDoc(ref, profile));
  });
  await check('stage6 keep-server fence preserves legacy contents and suppresses old version-zero writes', async () => {
    const [, ref] = await contact({ ...profile, backup: { opaque: 'preserved' } });
    await runTransaction(ref.firestore, async tx => {
      await tx.get(ref);
      tx.update(ref, { contactVersion: 1, mutationId: 'resolve', creationId: null, contactDeleted: false });
    });
    const data = (await getDoc(ref)).data();
    assert.deepEqual(data.backup, { opaque: 'preserved' });
    assert.equal(data.name, profile.name);
    await denied(() => updateDoc(ref, { name: 'Stale', contactVersion: 1, mutationId: 'old' }));
    await denied(() => setDoc(ref, marker(null, 1)));
  });
  await check('stage6 delete replacement erases every profile/unknown field', async () => {
    const [, ref] = await contact({ ...active('stable'), privateBackup: { ...profile } });
    await setDoc(ref, marker('stable', 2));
    const data = (await getDoc(ref)).data();
    assert.deepEqual(Object.keys(data).sort(), ['contactDeleted', 'contactVersion', 'creationId', 'deletedAt', 'mutationId']);
    assert.ok(data.deletedAt instanceof Timestamp);
    await denied(() => deleteDoc(ref));
    await denied(() => updateDoc(ref, { contactVersion: 3, mutationId: 'again' }));
    await denied(() => setDoc(ref, data));
    await denied(() => setDoc(ref, active('stable', 3, 'resurrect')));
    await denied(() => setDoc(ref, profile));
  });
  await check('stage6 missing remove marker blocks late creation and physical delete', async () => {
    const [, ref] = await contact();
    await setDoc(ref, marker(null));
    await denied(() => setDoc(ref, active('stable')));
    await denied(() => setDoc(ref, profile));
    await denied(() => deleteDoc(ref));
  });
  for (const [label, fields] of [
    ['name retained', { name: 'private' }], ['birth retained', { birth: 'private' }],
    ['unknown retained', { backup: profile }], ['fake timestamp', { deletedAt: Timestamp.fromMillis(0) }],
    ['null timestamp', { deletedAt: null }], ['changed creation', { creationId: 'other' }],
    ['wrong version', { contactVersion: 3 }],
  ]) {
    await check(`stage6 marker rejects ${label}`, async () => {
      const [, ref] = await contact(active('stable'));
      await denied(() => setDoc(ref, { ...marker('stable', 2), ...fields }));
      assert.equal((await getDoc(ref)).data().contactDeleted, false);
    });
  }
  await check('stage6 active physical delete denied; malformed old profile can be erased', async () => {
    const [, ref] = await contact(active('stable'));
    await denied(() => deleteDoc(ref));
    await admin(d => setDoc(doc(d, ref.path), { name: 15, birth: 'x', backup: profile }));
    await setDoc(ref, marker(null));
    assert.equal((await getDoc(ref)).data().contactDeleted, true);
  });
  await check('stage6 gated actor cannot create/update/delete markers; owner read remains', async () => {
    const [owner, ref] = await contact(active('stable'));
    await admin(d => setDoc(doc(d, 'accountDeletionJobs', owner), { requested: true }));
    await getDoc(ref);
    await denied(() => updateDoc(ref, { contactVersion: 2, mutationId: 'blocked' }));
    await denied(() => setDoc(ref, marker('stable', 2)));
    await denied(() => deleteDoc(ref));
    await denied(() => setDoc(doc(db(owner), 'users', owner, 'contacts', 'new'), active('new')));
  });
  await check('stage6 parentless owner write denied', async () => {
    const owner = uid();
    await denied(() => setDoc(doc(db(owner), 'users', owner, 'contacts', 'new'), active('new')));
  });
  await check('stage6 concurrent transaction cannot overwrite; explicit retry sees conflict', async () => {
    const [, ref] = await contact(active('stable'));
    let release;
    let read;
    const gate = new Promise(resolve => { release = resolve; });
    const firstRead = new Promise(resolve => { read = resolve; });
    let attempts = 0;
    const attempt = async tx => {
      const snap = await tx.get(ref);
      attempts++;
      if (attempts === 1) { read(); await gate; }
      if (snap.data().contactVersion !== 1) return 'conflict';
      tx.update(ref, { name: 'Stale', contactVersion: 2, mutationId: 'stale' });
      return 'applied';
    };
    // The emulator can evaluate the revision rule before the stale read's
    // precondition, yielding permission-denied rather than an automatic retry.
    const pending = runTransaction(ref.firestore, attempt).catch(error => {
      assert.equal(error.code, 'permission-denied');
      return 'denied';
    });
    await firstRead;
    await updateDoc(ref, { name: 'Newer', contactVersion: 2, mutationId: 'other' });
    release();
    assert.ok(['conflict', 'denied'].includes(await pending));
    assert.equal(await runTransaction(ref.firestore, attempt), 'conflict');
    assert.equal((await getDoc(ref)).data().name, 'Newer');
  });
  for (const [label, malformed] of [
    ['calendar', { birth: '1990-02-30' }],
    ['syntax', { birth: 'not-a-date' }],
    ['primitive name', { name: 123 }],
  ]) {
    await check(`stage6 repair ${label} replaces poison but preserves real server SDK-valued snapshot`, async () => {
      const [, ref] = await contact();
      const original = { ...profile, ...malformed, card: 'poison', profileRevision: 'bad',
        profileUpdatedAt: false, unknown: { timestamp: Timestamp.fromMillis(1234),
          location: new GeoPoint(1, 2), reference: ref, nested: [false, null, 'original'] } };
      await admin(d => setDoc(doc(d, ref.path), original));
      await runTransaction(ref.firestore, async tx => {
        const raw = (await tx.get(ref)).data();
        const { contactRecovery, ...source } = raw;
        assert.equal(contactRecovery, undefined);
        tx.set(ref, { ...profile, contactVersion: 1, mutationId: 'repair', creationId: null,
          contactDeleted: false, contactRecovery: [source] });
      });
      const result = (await getDoc(ref)).data();
      assert.equal(result.name, profile.name);
      assert.equal(result.birth, profile.birth);
      assert.equal('card' in result, false);
      assert.equal('profileRevision' in result, false);
      assert.equal('profileUpdatedAt' in result, false);
      assert.equal('unknown' in result, false);
      assert.equal(result.contactRecovery.length, 1);
      const saved = result.contactRecovery[0];
      assert.equal(saved.name, original.name);
      assert.equal(saved.birth, original.birth);
      assert.equal(saved.card, original.card);
      assert.equal(saved.profileRevision, original.profileRevision);
      assert.equal(saved.unknown.timestamp.isEqual(original.unknown.timestamp), true);
      assert.equal(saved.unknown.location.isEqual(original.unknown.location), true);
      assert.equal(saved.unknown.reference.path, ref.path);
      assert.deepEqual(saved.unknown.nested, original.unknown.nested);
      await denied(() => setDoc(ref, { ...profile, contactVersion: 1, mutationId: 'stale-repair',
        creationId: null, contactDeleted: false, contactRecovery: [saved] }));
      await setDoc(ref, marker(null, 2));
      assert.equal('contactRecovery' in (await getDoc(ref)).data(), false);
    });
  }
  await check('stage6 repair appends flat immutable snapshots up to three; delete erases all', async () => {
    const original = { ...profile, birth: 'broken', opaque: ['private'] };
    const [, ref] = await contact();
    await admin(d => setDoc(doc(d, ref.path), original));
    let previous = [];
    for (let version = 1; version <= 3; version++) {
      await runTransaction(ref.firestore, async tx => {
        const raw = (await tx.get(ref)).data();
        const { contactRecovery = [], ...source } = raw;
        previous = [...contactRecovery, source];
        tx.set(ref, { ...profile, contactVersion: version, mutationId: `repair-${version}`,
          creationId: null, contactDeleted: false, contactRecovery: previous });
      });
      const raw = (await getDoc(ref)).data();
      assert.equal(raw.contactRecovery.length, version);
      assert.deepEqual(raw.contactRecovery[0], original);
      assert.equal(raw.contactRecovery.every(copy => !('contactRecovery' in copy)), true);
    }
    const latest = (await getDoc(ref)).data();
    await denied(() => setDoc(ref, { ...latest, contactVersion: 4, mutationId: 'overflow',
      contactRecovery: [...previous, { fourth: true }] }));
    await setDoc(ref, marker(null, 4));
    assert.equal('contactRecovery' in (await getDoc(ref)).data(), false);
  });
  for (const [label, recovery] of [
    ['null', null], ['map', {}], ['primitive', ['bad']], ['oversized', [{}, {}, {}, {}]],
    ['nested recovery', [{ contactRecovery: [] }]],
  ]) {
    await check(`stage6 invalid recovery ${label} denied for create and active update`, async () => {
      const [, ref] = await contact();
      await denied(() => setDoc(ref, { ...active('stable'), contactRecovery: recovery }));
      await denied(() => setDoc(ref, { ...profile, contactRecovery: recovery }));
      await setDoc(ref, active('stable'));
      await denied(() => updateDoc(ref, { contactVersion: 2, mutationId: 'repair', contactRecovery: recovery }));
    });
  }
  for (const [label, replacement] of [
    ['drop', []], ['alter', [{ old: 'changed' }, { second: true }]],
    ['reorder', [{ second: true }, { old: 'original' }]],
  ]) {
    await check(`stage6 recovery snapshots cannot ${label} during active replacement`, async () => {
      const recovery = [{ old: 'original' }, { second: true }];
      const [, ref] = await contact({ ...active('stable'), contactRecovery: recovery });
      await denied(() => setDoc(ref, { ...active('stable', 2, 'alter'), contactRecovery: replacement }));
      assert.deepEqual((await getDoc(ref)).data().contactRecovery, recovery);
    });
  }
  await check('stage6 malformed recovery cannot be discarded by repair but permits raw tombstone removal', async () => {
    const [, ref] = await contact();
    const bad = { ...profile, name: 123, contactVersion: 2, contactRecovery: { backup: 'private' } };
    await admin(d => setDoc(doc(d, ref.path), bad));
    await denied(() => setDoc(ref, { ...profile, contactVersion: 3, mutationId: 'repair',
      creationId: null, contactDeleted: false, contactRecovery: [] }));
    await setDoc(ref, marker(null, 3));
    assert.deepEqual(Object.keys((await getDoc(ref)).data()).sort(),
      ['contactDeleted', 'contactVersion', 'creationId', 'deletedAt', 'mutationId']);
  });
  await check('stage6 active same-recovery profile update remains permitted', async () => {
    const copies = [{ old: 'original' }];
    const [, ref] = await contact({ ...active('stable'), contactRecovery: copies });
    await updateDoc(ref, { name: 'Changed', contactVersion: 2, mutationId: 'edit' });
    assert.deepEqual((await getDoc(ref)).data().contactRecovery, copies);
  });
  for (const version of [0, 2]) {
    for (const [label, recovery] of [['null', null], ['bad map', { private: true }], ['full', [{}, {}, {}]]]) {
      await check(`stage6 keep-server fence version ${version} preserves malformed source/${label} then allows delete`, async () => {
        const [, ref] = await contact();
        const raw = { name: 123, birth: 456, profileRevision: 'bad', deletedAt: 'legacy-poison',
          contactRecovery: recovery, unknown: { value: 'private', at: Timestamp.fromMillis(1234) },
          ...(version ? { contactVersion: version } : {}) };
        await admin(d => setDoc(doc(d, ref.path), raw));
        const fence = { contactVersion: version + 1, mutationId: 'keep-server', creationId: null, contactDeleted: false };
        await runTransaction(ref.firestore, async tx => {
          await tx.get(ref);
          tx.update(ref, fence);
        });
        assert.deepEqual((await getDoc(ref)).data(), { ...raw, ...fence });
        await denied(() => updateDoc(ref, { contactVersion: version + 1, mutationId: 'old-cas' }));
        await setDoc(ref, marker(null, version + 2));
        assert.equal('contactRecovery' in (await getDoc(ref)).data(), false);
      });
    }
  }
  for (const [label, changed] of [
    ['name', { name: 999 }], ['birth', { birth: 123 }],
    ['unknown added', { extra: 'not-a-fence' }], ['unknown removed', { unknown: deleteField() }],
    ['recovery removed', { contactRecovery: deleteField() }], ['recovery replaced', { contactRecovery: [] }],
    ['poison removed', { profileRevision: deleteField() }],
  ]) {
    await check(`stage6 metadata fence cannot change ${label} on malformed source`, async () => {
      const [, ref] = await contact();
      const raw = { name: 12, birth: 34, profileRevision: 'bad', unknown: 'private', contactRecovery: null };
      await admin(d => setDoc(doc(d, ref.path), raw));
      await denied(() => updateDoc(ref, { contactVersion: 1, mutationId: 'fence',
        creationId: null, contactDeleted: false, ...changed }));
      assert.deepEqual((await getDoc(ref)).data(), raw);
    });
  }
  await check('stage6 fence preserves valid creation ID and cannot fix invalid lifecycle metadata', async () => {
    const [, ref] = await contact();
    const raw = { name: 12, contactVersion: 2, creationId: 'stable', contactDeleted: false };
    await admin(d => setDoc(doc(d, ref.path), raw));
    await updateDoc(ref, { contactVersion: 3, mutationId: 'fence' });
    await denied(() => updateDoc(ref, { contactVersion: 4, mutationId: 'alter-creation', creationId: null }));
    for (const invalid of [{ creationId: 'other' }, { contactVersion: '3' }, { contactVersion: null }, { contactDeleted: 'false' }]) {
      await admin(d => setDoc(doc(d, ref.path), { ...raw, ...invalid }));
      await denied(() => updateDoc(ref, { contactVersion: 3, mutationId: 'fence', creationId: 'stable', contactDeleted: false }));
    }
  });
  await check('stage6 malformed-source fences remain owner/active-only and cannot mutate tombstones', async () => {
    const [owner, ref] = await contact();
    await admin(d => setDoc(doc(d, ref.path), { name: 12, contactRecovery: null }));
    const other = await user();
    const fence = { contactVersion: 1, mutationId: 'fence', creationId: null, contactDeleted: false };
    await denied(() => updateDoc(doc(db(other), ref.path), fence));
    await denied(() => updateDoc(doc(anon(), ref.path), fence));
    await admin(d => setDoc(doc(d, 'accountDeletionJobs', owner), { requested: true }));
    await denied(() => updateDoc(ref, fence));
    const [, deleted] = await contact();
    await setDoc(deleted, marker(null));
    await denied(() => updateDoc(deleted, { ...fence, contactVersion: 2 }));
  });
  await check('stage6 Admin account cleanup bypasses tombstone client delete denial', async () => {
    const [, ref] = await contact();
    await setDoc(ref, marker(null));
    await admin(d => deleteDoc(doc(d, ref.path)));
    assert.equal((await getDoc(ref)).exists(), false);
  });
} finally {
  await finish();
}
