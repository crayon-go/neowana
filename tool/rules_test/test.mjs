// firestore.rules 단위 테스트.
//
// 이 규칙의 급소는 세 가지라 그것부터 검증한다:
//  1) 초대코드 검증만으로 연결 생성을 지키는 create 규칙 (Functions 없음)
//  2) links 미러의 1-depth 읽기 (친구의 지도는 보이고, 친구의 친구는 안 보임)
//  3) 리스트 쿼리 증명 가능성 (arrayContains / 서브컬렉션 list)
//
// 실행: cd tool/rules_test && npm install && npm run test

import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc,
  collection, query, where, writeBatch, serverTimestamp,
} from 'firebase/firestore';

const A = 'alice';
const B = 'bob';
const C = 'carol';
const connId = (x, y) => (x < y ? `${x}_${y}` : `${y}_${x}`);

const card = { name: '누군가', gan: 0, yearZhi: 0, elements: [2, 2, 2, 1, 1] };

let passed = 0;
let failed = 0;
async function check(label, promise) {
  try {
    await promise;
    passed++;
    console.log(`  ✓ ${label}`);
  } catch (e) {
    failed++;
    console.error(`  ✗ ${label}\n    ${e.message}`);
  }
}

const env = await initializeTestEnvironment({
  projectId: 'demo-neowana',
  firestore: { rules: readFileSync('firestore.rules', 'utf8') },
});

const db = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

// A가 코드를 만들고 B가 수령해 연결된 상태를 만드는 헬퍼.
async function connect(codeOwner, redeemer, code) {
  const d = db(codeOwner);
  await setDoc(doc(d, 'inviteCodes', code), {
    ownerUid: codeOwner, ownerName: '주인', ownerCard: card,
    createdAt: serverTimestamp(),
  });
  const r = db(redeemer);
  const batch = writeBatch(r);
  batch.set(doc(r, 'connections', connId(codeOwner, redeemer)), {
    uids: [codeOwner, redeemer].sort(), inviteCode: code,
    createdAt: serverTimestamp(),
  });
  batch.set(doc(r, 'users', redeemer, 'links', codeOwner), {
    name: '주인', card, createdAt: serverTimestamp(),
  });
  batch.set(doc(r, 'users', codeOwner, 'links', redeemer), {
    name: '수령인', card, createdAt: serverTimestamp(),
  });
  await batch.commit();
}

console.log('users / contacts');
await check('본인 프로필 쓰기 허용',
  assertSucceeds(setDoc(doc(db(A), 'users', A), { name: 'A', birth: 'x', card })));
await check('남의 프로필 읽기 거부',
  assertFails(getDoc(doc(db(B), 'users', A))));
await check('비로그인 읽기 거부',
  assertFails(getDoc(doc(anon(), 'users', A))));
await check('본인 연락처 쓰기 허용',
  assertSucceeds(setDoc(doc(db(A), 'users', A, 'contacts', 'c1'), { name: '지인', birth: 'x' })));
await check('남의 연락처 읽기 거부(친구여도)',
  assertFails(getDoc(doc(db(B), 'users', A, 'contacts', 'c1'))));

console.log('inviteCodes');
await check('내 코드 만들기 허용',
  assertSucceeds(setDoc(doc(db(A), 'inviteCodes', 'AAAAAA'), {
    ownerUid: A, ownerName: 'A', ownerCard: card, createdAt: serverTimestamp(),
  })));
await check('남 명의 코드 만들기 거부',
  assertFails(setDoc(doc(db(B), 'inviteCodes', 'FORGED'), {
    ownerUid: A, ownerName: 'A', ownerCard: card, createdAt: serverTimestamp(),
  })));
await check('로그인 사용자의 코드 단건 조회 허용',
  assertSucceeds(getDoc(doc(db(B), 'inviteCodes', 'AAAAAA'))));
await check('코드 목록 나열 거부',
  assertFails(getDocs(collection(db(B), 'inviteCodes'))));
await check('주인의 초대장 이름·카드 갱신 허용',
  assertSucceeds(updateDoc(doc(db(A), 'inviteCodes', 'AAAAAA'), {
    ownerName: '새이름', ownerCard: card,
  })));
await check('주인이라도 ownerUid 변경 거부',
  assertFails(updateDoc(doc(db(A), 'inviteCodes', 'AAAAAA'), { ownerUid: B })));
await check('남의 초대장 갱신 거부',
  assertFails(updateDoc(doc(db(B), 'inviteCodes', 'AAAAAA'), { ownerName: 'x' })));

console.log('connections 생성 (초대 수령)');
{
  // B가 A의 코드 AAAAAA로 정상 수령 — 배치 전체가 통과해야 한다.
  const r = db(B);
  const batch = writeBatch(r);
  batch.set(doc(r, 'connections', connId(A, B)), {
    uids: [A, B].sort(), inviteCode: 'AAAAAA', createdAt: serverTimestamp(),
  });
  batch.set(doc(r, 'users', B, 'links', A), { name: 'A', card, createdAt: serverTimestamp() });
  batch.set(doc(r, 'users', A, 'links', B), { name: 'B', card, createdAt: serverTimestamp() });
  await check('정상 수령 배치 허용', assertSucceeds(batch.commit()));
}
await check('자기 코드 수령 거부',
  assertFails(setDoc(doc(db(A), 'connections', connId(A, C)), {
    uids: [A, C].sort(), inviteCode: 'AAAAAA', createdAt: serverTimestamp(),
  })));
await check('코드 주인이 구성원이 아니면 거부(위조)',
  assertFails(setDoc(doc(db(C), 'connections', connId(C, 'dave')), {
    uids: [C, 'dave'].sort(), inviteCode: 'AAAAAA', createdAt: serverTimestamp(),
  })));
await check('없는 코드로 생성 거부',
  assertFails(setDoc(doc(db(C), 'connections', connId(A, C)), {
    uids: [A, C].sort(), inviteCode: 'NOPE99', createdAt: serverTimestamp(),
  })));
await check('id가 정렬 규칙과 다르면 거부',
  assertFails(setDoc(doc(db(B), 'connections', `${B}_zz_${A}`, ), {
    uids: [A, B].sort(), inviteCode: 'AAAAAA', createdAt: serverTimestamp(),
  })));
await check('links만 단독 생성은 거부(연결 문서 없이)',
  assertFails(setDoc(doc(db(C), 'users', C, 'links', 'dave'), {
    name: 'D', card, createdAt: serverTimestamp(),
  })));

console.log('links 읽기 (1-depth)');
await connect(B, C, 'BBBBBB'); // B–C 연결 → C는 B와 친구, A와는 남
await check('내 links 목록 허용',
  assertSucceeds(getDocs(collection(db(A), 'users', A, 'links'))));
await check('친구의 links 목록 허용 (친구 지도)',
  assertSucceeds(getDocs(collection(db(C), 'users', B, 'links'))));
await check('친구의 친구 links 거부 (2-depth 차단)',
  assertFails(getDocs(collection(db(C), 'users', A, 'links'))));
await check('남의 links 거부',
  assertFails(getDocs(collection(db(C), 'users', A, 'links'))));

console.log('links 갱신 (프로필 전파)');
await check('상대 목록의 내 항목 갱신 허용',
  assertSucceeds(updateDoc(doc(db(B), 'users', A, 'links', B), {
    name: 'B2', card,
  })));
await check('name·card 외 필드 갱신 거부',
  assertFails(updateDoc(doc(db(B), 'users', A, 'links', B), {
    name: 'B2', hacked: true,
  })));
await check('제3자의 links 항목 갱신 거부',
  assertFails(updateDoc(doc(db(C), 'users', A, 'links', B), { name: 'X' })));

console.log('connections 조회·삭제');
await check('내 연결 arrayContains 쿼리 허용',
  assertSucceeds(getDocs(query(
    collection(db(A), 'connections'), where('uids', 'array-contains', A)))));
await check('남의 연결 arrayContains 쿼리 거부',
  assertFails(getDocs(query(
    collection(db(C), 'connections'), where('uids', 'array-contains', A)))));
await check('구성원의 연결 문서 수정 거부(불변)',
  assertFails(updateDoc(doc(db(A), 'connections', connId(A, B)), { inviteCode: 'ZZZZZZ' })));
{
  const r = db(A);
  const batch = writeBatch(r);
  batch.delete(doc(r, 'connections', connId(A, B)));
  batch.delete(doc(r, 'users', A, 'links', B));
  batch.delete(doc(r, 'users', B, 'links', A));
  await check('연결 끊기 배치 허용', assertSucceeds(batch.commit()));
}
await check('연결 끊긴 뒤 links 읽기 거부',
  assertFails(getDocs(collection(db(B), 'users', A, 'links'))));

await env.cleanup();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
