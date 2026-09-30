import '../data/remote/connection_repo.dart';
import '../data/remote/contact_repo.dart';
import '../data/saju_card.dart';
import 'daily_notice.dart';
import 'invite_pass.dart';

/// 인연 화면과 같은 pairKey로 알림 문구용 인연 목록을 만든다.
Future<List<NoticePerson>> fetchNoticePeople(String uid) async {
  final (links, contacts) = await (
    ConnectionRepo.instance.fetchLinks(uid),
    ContactRepo.instance.fetch(uid),
  ).wait;
  InvitePass.instance.observe(uid, links.items).ignore();
  return [
    for (final p in links.items)
      NoticePerson(name: p.name, card: p.card, pairKey: connIdOf(uid, p.uid)),
    for (final c in contacts.items)
      if (c.profile.isValid)
        NoticePerson(
          name: c.profile.name,
          card: SajuCard.of(c.profile),
          pairKey: 'c|${c.id}',
        ),
  ];
}
