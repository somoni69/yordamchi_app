import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/session.dart';
import '../../shared/widgets/address_fields.dart';

/// Введённое в шторке «Куда привезти?»: закрыли и открыли снова — всё на месте. Только в памяти, на диск не пишем.
class ContactDraft {
  String? name;
  String? phone;
  AddressDraft? address;

  void clear() => name = phone = address = null;

  String? _owner;

  /// Вышли из профиля — чужие телефон и адрес следующему клиенту не показываем. Гость, ставший клиентом, — тот же человек.
  void openFor(String? customerId) {
    if (_owner != null && _owner != customerId) clear();
    _owner = customerId;
  }
}

/// Недописанное в остальных шторках с адресом (новый адрес, «Изменить» в бланке, адрес в карточке чата):
/// «Назад», крестик или касание мимо — не повод набирать заново. Сохранили — забыли. Только в памяти.
class FormDrafts {
  final Map<String, Object> _forms = {};
  String? _owner;

  void _check(String? customerId) {
    if (_owner != null && _owner != customerId) _forms.clear();
    _owner = customerId;
  }
}

/// Недописанное в одной шторке.
class FormDraft<T extends Object> {
  FormDraft(WidgetRef ref, this._key) : _all = ref.read(formDraftsProvider) {
    _all._check(ref.read(sessionProvider)?.id);
  }

  final FormDrafts _all;
  final String _key;

  T? get value => _all._forms[_key] as T?;
  void keep(T value) => _all._forms[_key] = value;
  void forget() => _all._forms.remove(_key);
}

final formDraftsProvider = Provider<FormDrafts>((ref) => FormDrafts());

final contactDraftProvider = Provider<ContactDraft>((ref) => ContactDraft());
