// Tells the invite owner that someone connected with their code.
const STALE = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);
const MAX_TOKENS = 10;

// The app stores the inviter's language on the token doc only when it is not Korean.
export const noticeCopy = (name, lang = 'ko') => (lang === 'ja'
  ? {
    title: '新しいご縁がつながりました',
    body: `${name}さんがあなたの招待でつながりました。今日のふたりの相性をチェックしてみましょう。`,
  }
  : {
    title: '새 인연이 연결됐어요',
    body: `${name}님이 내 초대로 연결했어요. 오늘 둘의 궁합을 확인해 보세요.`,
  });

const cleanName = (value, lang = 'ko') => {
  const name = typeof value === 'string' ? value.trim() : '';
  return name && name.length <= 12 ? name : (lang === 'ja' ? '友だち' : '친구');
};

export function createConnectionNotice({ db, messaging }) {
  const get = (path) => db.doc(path).get();

  async function inviterOf(uids, code) {
    const invite = await get(`inviteCodes/${code}`);
    const owner = invite.exists ? invite.data().ownerUid : undefined;
    if (uids.includes(owner)) return owner;
    // The code may have been rotated after redemption; the profile keeps the current one.
    for (const uid of uids) {
      const user = await get(`users/${uid}`);
      if (user.exists && user.data().inviteCode === code) return uid;
    }
    return undefined;
  }

  return async function notify(data) {
    const uids = data?.uids;
    const code = data?.inviteCode;
    if (!Array.isArray(uids) || uids.length !== 2 || uids[0] === uids[1]
      || !uids.every((u) => typeof u === 'string' && u) || typeof code !== 'string') {
      return 'invalid';
    }
    const inviter = await inviterOf(uids, code);
    if (!inviter) return 'no-inviter';
    const redeemer = uids.find((u) => u !== inviter);
    const [user, job, link, stored] = await Promise.all([
      get(`users/${inviter}`),
      get(`accountDeletionJobs/${inviter}`),
      get(`users/${inviter}/links/${redeemer}`),
      get(`pushTokens/${inviter}`),
    ]);
    if (!user.exists || job.exists) return 'inactive';
    const tokens = [...new Set((stored.exists ? stored.data().tokens : null) ?? [])]
      .filter((t) => typeof t === 'string' && t).slice(0, MAX_TOKENS);
    if (tokens.length === 0) return 'no-tokens';

    const lang = stored.exists && stored.data().lang === 'ja' ? 'ja' : 'ko';
    const name = cleanName(link.exists ? link.data().name : undefined, lang);
    const result = await messaging.sendEachForMulticast({
      tokens,
      notification: noticeCopy(name, lang),
      android: {
        priority: 'high',
        notification: { channelId: 'connections', visibility: 'private' },
      },
      data: { type: 'connection' },
    });
    const stale = tokens.filter((_, i) => {
      const r = result.responses[i];
      return r && !r.success && STALE.has(r.error?.code);
    });
    if (stale.length > 0) {
      const ref = db.doc(`pushTokens/${inviter}`);
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) return;
        const kept = (snap.data().tokens ?? []).filter((t) => !stale.includes(t));
        tx.update(ref, { tokens: kept });
      });
    }
    return result.successCount > 0 ? 'sent' : 'failed';
  };
}
