// Push token documents: owner-write only, never readable by clients.
import { doc, getDocFromServer as getDoc, setDoc, updateDoc, deleteDoc,
  serverTimestamp, arrayUnion, arrayRemove, Timestamp } from 'firebase/firestore';
import { db, uid, check, denied, user, admin } from './helpers.mjs';

const ref = (actor, owner = actor) => doc(db(actor), 'pushTokens', owner);
const tokens = (n) => Array.from({ length: n }, (_, i) => `t${i}`);

{
  const a = await user(); const b = await user();
  await check('own push token merge', () => setDoc(ref(a),
    { tokens: arrayUnion('t0'), updatedAt: serverTimestamp() }, { merge: true }));
  await check('own push token add', () => updateDoc(ref(a),
    { tokens: arrayUnion('t1'), updatedAt: serverTimestamp() }));
  await check('own push token remove', () => updateDoc(ref(a),
    { tokens: arrayRemove('t1'), updatedAt: serverTimestamp() }));
  await check('own push token read denied', () => denied(() => getDoc(ref(a))));
  await check('other push token read denied', () => denied(() => getDoc(ref(b, a))));
  await check('other push token write denied', () => denied(() => setDoc(ref(b, a),
    { tokens: ['x'], updatedAt: serverTimestamp() })));
  await check('push token extra field denied', () => denied(() => updateDoc(ref(a),
    { note: 'x', updatedAt: serverTimestamp() })));
  await check('push token lang ja', () => setDoc(ref(a),
    { tokens: arrayUnion('t0'), updatedAt: serverTimestamp(), lang: 'ja' }, { merge: true }));
  await check('push token lang unknown denied', () => denied(() => setDoc(ref(a),
    { tokens: arrayUnion('t0'), updatedAt: serverTimestamp(), lang: 'fr' }, { merge: true })));
  await check('push token client time denied', () => denied(() => updateDoc(ref(a),
    { tokens: ['t0'], updatedAt: Timestamp.now() })));
  await check('push token non-list denied', () => denied(() => setDoc(ref(a),
    { tokens: 't0', updatedAt: serverTimestamp() })));
  await check('push token list cap', () => setDoc(ref(a),
    { tokens: tokens(10), updatedAt: serverTimestamp() }));
  await check('push token over cap denied', () => denied(() => updateDoc(ref(a),
    { tokens: arrayUnion('t10'), updatedAt: serverTimestamp() })));
  await check('other push token delete denied', () => denied(() => deleteDoc(ref(b, a))));
  await check('own push token delete', () => deleteDoc(ref(a)));
}

{
  const ghost = uid();
  await check('push token without profile denied', () => denied(() => setDoc(ref(ghost),
    { tokens: ['t0'], updatedAt: serverTimestamp() })));
  const a = await user();
  await admin((d) => setDoc(doc(d, 'accountDeletionJobs', a), {}));
  await check('push token during deletion denied', () => denied(() => setDoc(ref(a),
    { tokens: ['t0'], updatedAt: serverTimestamp() })));
  await check('push token delete during deletion', () => deleteDoc(ref(a)));
}
