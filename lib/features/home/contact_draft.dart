import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets/address_fields.dart';

/// Введённое в шторке «Куда привезти?»: закрыли и открыли снова — всё на месте. Только в памяти, на диск не пишем.
class ContactDraft {
  String? name;
  String? phone;
  AddressDraft? address;

  void clear() => name = phone = address = null;
}

final contactDraftProvider = Provider<ContactDraft>((ref) => ContactDraft());
