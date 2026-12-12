// Models of FN Reader API's invoice resource (JSON:API type "invoices").
//
// Every detail may be null: SYGDEF does not always show every value, and
// `status: found` comes without details. Decimals stay strings, exactly as
// the API sends them ("185041321.10"), so no precision is lost: the app
// only displays them.

typedef Json = Map<String, Object?>;

String? _string(Object? value) => value is String ? value : null;

int? _int(Object? value) => value is int ? value : null;

Json? _object(Object? value) => value is Map<String, Object?> ? value : null;

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

List<T>? _objects<T>(Object? value, T Function(Json) parse) => value is List
    ? value.whereType<Map<String, Object?>>().map(parse).toList()
    : null;

enum InvoiceStatus {
  /// SYGDEF knows the invoice and returned all its details.
  verified,

  /// SYGDEF knows the invoice but shows its details only with the NID.
  found,

  /// A status this app does not know.
  unknown;

  static InvoiceStatus parse(Object? value) => switch (value) {
        'verified' => InvoiceStatus.verified,
        'found' => InvoiceStatus.found,
        _ => InvoiceStatus.unknown,
      };
}

class Invoice {
  const Invoice({required this.id, required this.attributes});

  /// The Code DEF/DGI.
  final String id;
  final InvoiceAttributes attributes;

  /// Throws [FormatException] when the resource is not an invoice.
  factory Invoice.fromJson(Json json) {
    final id = json['id'];
    final attributes = _object(json['attributes']);
    if (json['type'] != 'invoices' || id is! String || attributes == null) {
      throw const FormatException('Not an "invoices" resource');
    }
    return Invoice(id: id, attributes: InvoiceAttributes.fromJson(attributes));
  }
}

class InvoiceAttributes {
  const InvoiceAttributes({
    required this.status,
    this.nid,
    this.message,
    this.number,
    this.kind,
    this.issuedAt,
    this.seller,
    this.client,
    this.items,
    this.taxes,
    this.totals,
    this.payment,
    this.comments = const [],
    this.security,
    this.checkedAt,
  });

  final InvoiceStatus status;
  final String? nid;

  /// SYGDEF's message, if any.
  final String? message;
  final String? number;
  final String? kind;

  /// SYGDEF's local time, without offset ("2026-11-30T15:08:11").
  final String? issuedAt;
  final Seller? seller;
  final Client? client;
  final List<InvoiceItem>? items;
  final List<TaxRow>? taxes;
  final Totals? totals;
  final Payment? payment;
  final List<String> comments;
  final InvoiceSecurity? security;

  /// When SYGDEF answered this request (ISO 8601 date-time).
  final String? checkedAt;

  factory InvoiceAttributes.fromJson(Json json) {
    final seller = _object(json['seller']);
    final client = _object(json['client']);
    final totals = _object(json['totals']);
    final payment = _object(json['payment']);
    final security = _object(json['security']);
    return InvoiceAttributes(
      status: InvoiceStatus.parse(json['status']),
      nid: _string(json['nid']),
      message: _string(json['message']),
      number: _string(json['number']),
      kind: _string(json['kind']),
      issuedAt: _string(json['issuedAt']),
      seller: seller == null ? null : Seller.fromJson(seller),
      client: client == null ? null : Client.fromJson(client),
      items: _objects(json['items'], InvoiceItem.fromJson),
      taxes: _objects(json['taxes'], TaxRow.fromJson),
      totals: totals == null ? null : Totals.fromJson(totals),
      payment: payment == null ? null : Payment.fromJson(payment),
      comments: _strings(json['comments']),
      security: security == null ? null : InvoiceSecurity.fromJson(security),
      checkedAt: _string(json['checkedAt']),
    );
  }
}

class Seller {
  const Seller({
    this.name,
    this.nif,
    this.pointOfSale,
    this.address = const [],
    this.phone,
    this.email,
    this.operator,
  });

  final String? name;
  final String? nif;
  final String? pointOfSale;
  final List<String> address;
  final String? phone;
  final String? email;
  final String? operator;

  factory Seller.fromJson(Json json) => Seller(
        name: _string(json['name']),
        nif: _string(json['nif']),
        pointOfSale: _string(json['pointOfSale']),
        address: _strings(json['address']),
        phone: _string(json['phone']),
        email: _string(json['email']),
        operator: _string(json['operator']),
      );
}

class Client {
  const Client({
    this.type,
    this.name,
    this.nif,
    this.address,
    this.contact,
    this.extra = const {},
  });

  static const _known = {'type', 'name', 'nif', 'address', 'contact'};

  final String? type;
  final String? name;
  final String? nif;
  final String? address;
  final String? contact;

  /// Other labels SYGDEF may add, as label -> value.
  final Map<String, String> extra;

  factory Client.fromJson(Json json) => Client(
        type: _string(json['type']),
        name: _string(json['name']),
        nif: _string(json['nif']),
        address: _string(json['address']),
        contact: _string(json['contact']),
        extra: {
          for (final entry in json.entries)
            if (!_known.contains(entry.key) && entry.value is String)
              entry.key: entry.value! as String,
        },
      );
}

class InvoiceItem {
  const InvoiceItem({
    this.position,
    this.designation,
    this.taxGroups = const [],
    this.unitPrice,
    this.quantity,
    this.amount,
  });

  final int? position;
  final String? designation;
  final List<String> taxGroups;
  final String? unitPrice;
  final String? quantity;
  final String? amount;

  factory InvoiceItem.fromJson(Json json) => InvoiceItem(
        position: _int(json['position']),
        designation: _string(json['designation']),
        taxGroups: _strings(json['taxGroups']),
        unitPrice: _string(json['unitPrice']),
        quantity: _string(json['quantity']),
        amount: _string(json['amount']),
      );
}

class TaxRow {
  const TaxRow({this.label, this.group, this.amount});

  final String? label;
  final String? group;
  final String? amount;

  factory TaxRow.fromJson(Json json) => TaxRow(
        label: _string(json['label']),
        group: _string(json['group']),
        amount: _string(json['amount']),
      );
}

class Totals {
  const Totals({
    this.itemCount,
    this.vat,
    this.totalInclTax,
    this.currency,
    this.totalInclTaxUsd,
    this.exchangeRate,
    this.exchangeRateDate,
    this.amountInWords,
  });

  final int? itemCount;
  final String? vat;
  final String? totalInclTax;
  final String? currency;
  final String? totalInclTaxUsd;

  /// CDF for 1 USD.
  final String? exchangeRate;
  final String? exchangeRateDate;
  final String? amountInWords;

  factory Totals.fromJson(Json json) => Totals(
        itemCount: _int(json['itemCount']),
        vat: _string(json['vat']),
        totalInclTax: _string(json['totalInclTax']),
        currency: _string(json['currency']),
        totalInclTaxUsd: _string(json['totalInclTaxUsd']),
        exchangeRate: _string(json['exchangeRate']),
        exchangeRateDate: _string(json['exchangeRateDate']),
        amountInWords: _string(json['amountInWords']),
      );
}

class Payment {
  const Payment({this.method, this.paidInUsd});

  final String? method;
  final String? paidInUsd;

  factory Payment.fromJson(Json json) => Payment(
        method: _string(json['method']),
        paidInUsd: _string(json['paidInUsd']),
      );
}

class InvoiceSecurity {
  const InvoiceSecurity({
    this.defCode,
    this.nid,
    this.counters,
    this.signedAt,
    this.qr,
  });

  final String? defCode;
  final String? nid;
  final String? counters;
  final String? signedAt;
  final String? qr;

  factory InvoiceSecurity.fromJson(Json json) => InvoiceSecurity(
        defCode: _string(json['defCode']),
        nid: _string(json['nid']),
        counters: _string(json['counters']),
        signedAt: _string(json['signedAt']),
        qr: _string(json['qr']),
      );
}
