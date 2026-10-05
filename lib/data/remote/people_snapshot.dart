import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/lang.dart';
import '../profile.dart';
import 'connection_repo.dart';
import 'contact_repo.dart';

enum PersonReadKind { contact, link }

/// Only safeName and label are display text. IDs and raw source are not labels.
class PersonReadIssue {
  PersonReadIssue({
    required this.id,
    required this.safeName,
    required this.label,
    required this.kind,
    required Map<String, dynamic> raw,
    this.version,
    this.createdAt,
    this.draft,
    bool canRepair = false,
    bool canDelete = false,
  })  : raw = _freezeRaw(raw),
        canRepair = kind == PersonReadKind.contact && canRepair,
        canDelete = kind == PersonReadKind.contact && canDelete;

  final String id;
  final String safeName;
  final String label;
  final PersonReadKind kind;

  /// Native source for explicit owner-only repair/CAS. Never render a raw dump,
  /// or expose this/draft before confirming the private contact owner context.
  final Map<String, dynamic> raw;
  final int? version;
  final Timestamp? createdAt;
  final Profile? draft;
  final bool canRepair;
  final bool canDelete;
}

/// A read report, not a lossy list of the documents that happened to parse.
class PeopleSnapshot<T> {
  PeopleSnapshot({
    required List<T> items,
    required List<PersonReadIssue> issues,
    required this.fromCache,
    required this.hasPendingWrites,
  })  : items = List<T>.unmodifiable(items),
        issues = List<PersonReadIssue>.unmodifiable(issues);

  final List<T> items;
  final List<PersonReadIssue> issues;
  final bool fromCache;
  final bool hasPendingWrites;

  static PeopleSnapshot<ManualContact> fromContacts(
      QuerySnapshot<Map<String, dynamic>> snapshot) {
    final items = <ManualContact>[];
    final issues = <PersonReadIssue>[];
    for (final doc in snapshot.docs) {
      final raw = doc.data();
      final storedVersion = raw['contactVersion'];
      final version = !raw.containsKey('contactVersion')
          ? 0
          : storedVersion is int && storedVersion >= 0
              ? storedVersion
              : null;
      final creationValid =
          raw['creationId'] == null || raw['creationId'] == doc.id;
      const tombstoneKeys = {
        'contactVersion',
        'mutationId',
        'creationId',
        'contactDeleted',
        'deletedAt',
      };
      final mutation = raw['mutationId'];
      if (raw['contactDeleted'] == true &&
          raw.length == tombstoneKeys.length &&
          raw.keys.every(tombstoneKeys.contains) &&
          version != null &&
          version > 0 &&
          mutation is String &&
          validContactId(mutation) &&
          creationValid &&
          raw['deletedAt'] is Timestamp) {
        continue;
      }

      Profile? draft;
      try {
        draft = Profile.fromJson(raw);
      } catch (_) {
        // Keep the original even when a draft cannot be reconstructed.
      }
      final active =
          !raw.containsKey('contactDeleted') || raw['contactDeleted'] == false;
      final metadataValid = active && version != null && creationValid;
      final contact = ManualContact.fromDoc(doc);
      if (metadataValid && contact != null && contact.profile.isValid) {
        items.add(contact);
        continue;
      }
      final canDelete = metadataValid && _isJsonSource(contactSource(raw));
      final canRepair = canDelete && contactRecoveryCanAppend(raw);
      issues.add(PersonReadIssue(
        id: doc.id,
        safeName: _safeName(raw['name']),
        label: metadataValid ? tr('지인 정보를 확인해 주세요.') : tr('지인 저장 상태를 확인해 주세요.'),
        kind: PersonReadKind.contact,
        raw: raw,
        version: version,
        createdAt: raw['createdAt'] is Timestamp
            ? raw['createdAt'] as Timestamp
            : null,
        draft: draft,
        canRepair: canRepair,
        canDelete: canDelete,
      ));
    }
    return PeopleSnapshot<ManualContact>(
      items: items,
      issues: issues,
      fromCache: snapshot.metadata.isFromCache,
      hasPendingWrites: snapshot.metadata.hasPendingWrites,
    );
  }

  static PeopleSnapshot<LinkPerson> fromLinks(
      QuerySnapshot<Map<String, dynamic>> snapshot) {
    final items = <LinkPerson>[];
    final issues = <PersonReadIssue>[];
    for (final doc in snapshot.docs) {
      final link = LinkPerson.fromDoc(doc);
      if (link != null) {
        items.add(link);
        continue;
      }
      final raw = doc.data();
      issues.add(PersonReadIssue(
        id: doc.id,
        safeName: _safeName(raw['name']),
        label: tr('연결된 사람의 카드 정보를 확인할 수 없어요.'),
        kind: PersonReadKind.link,
        raw: raw,
        createdAt: raw['createdAt'] is Timestamp
            ? raw['createdAt'] as Timestamp
            : null,
      ));
    }
    return PeopleSnapshot<LinkPerson>(
      items: items,
      issues: issues,
      fromCache: snapshot.metadata.isFromCache,
      hasPendingWrites: snapshot.metadata.hasPendingWrites,
    );
  }
}

String _safeName(Object? value) {
  if (value is! String || value.trim().isEmpty) return tr('이름 확인 필요');
  return String.fromCharCodes(value.trim().runes.take(12));
}

bool _isJsonSource(Object? value) {
  if (value == null || value is String || value is bool) return true;
  if (value is num) return value.isFinite;
  if (value is List) return value.every(_isJsonSource);
  if (value is Map) {
    return value.keys.every((key) => key is String) &&
        value.values.every(_isJsonSource);
  }
  // Do not accept SDK objects even if they happen to implement toJson().
  return false;
}

Map<String, dynamic> _freezeRaw(Map<String, dynamic> raw) {
  Object? freeze(Object? value) {
    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.unmodifiable(
          value.map((key, item) => MapEntry(key, freeze(item))));
    }
    if (value is Map) {
      return Map.unmodifiable(
          value.map((key, item) => MapEntry(key, freeze(item))));
    }
    if (value is List) return List.unmodifiable(value.map(freeze));
    return value; // Preserve native Timestamp/GeoPoint/reference values for CAS.
  }

  return Map<String, dynamic>.unmodifiable(
      raw.map((key, value) => MapEntry(key, freeze(value))));
}
