// Sample FN Reader API documents, shaped after docs/fnreaderapi/open-api.json.
// All values are fake.

const fakeQr =
    'RDCF01;CD00000000-1;FAKECODE0000111122223333;A0000001X;20261130150811';

const Map<String, Object?> verifiedDocument = {
  'jsonapi': {'version': '1.1'},
  'data': [
    {
      'type': 'invoices',
      'id': 'FAKE-CODE-0000-1111-2222-3333',
      'attributes': {
        'status': 'verified',
        'nid': 'CD00000000-1',
        'message': null,
        'number': '2200000021/2026',
        'kind': 'FACTURE DE VENTE',
        'issuedAt': '2026-11-30T15:08:11',
        'seller': {
          'name': 'FAKE SELLER SARL',
          'nif': 'A0000001X',
          'pointOfSale': null,
          'address': ['1 Avenue Fake', 'Kinshasa'],
          'phone': null,
          'email': null,
          'operator': null,
        },
        'client': {
          'type': 'PM',
          'name': 'FAKE CLIENT SA',
          'nif': null,
          'address': null,
          'contact': null,
          'Extra label': 'extra value',
        },
        'items': [
          {
            'position': 1,
            'designation': 'Fake item',
            'taxGroups': ['B'],
            'unitPrice': '1000.00',
            'quantity': '2',
            'amount': '2000.00',
          },
        ],
        'taxes': [
          {'label': 'TVA [B] Taxable 16,00%', 'group': 'B', 'amount': '320.00'},
        ],
        'totals': {
          'itemCount': 1,
          'vat': '320.00',
          'totalInclTax': '2320.00',
          'currency': 'CDF',
          'totalInclTaxUsd': null,
          'exchangeRate': null,
          'exchangeRateDate': null,
          'amountInWords': null,
        },
        'payment': {'method': 'VIREMENT', 'paidInUsd': null},
        'comments': ['Fake comment'],
        'security': {
          'defCode': 'FAKE-CODE-0000-1111-2222-3333',
          'nid': 'CD00000000-1',
          'counters': '44/70 FV',
          'signedAt': '2026-11-30T15:08:11',
          'qr': fakeQr,
        },
        'checkedAt': '2026-12-01T10:00:00+00:00',
      },
    },
  ],
};

const Map<String, Object?> emptyDocument = {
  'jsonapi': {'version': '1.1'},
  'data': <Object?>[],
  'meta': {'message': 'Facture introuvable'},
};

Map<String, Object?> errorDocument(String status, String code) => {
      'jsonapi': {'version': '1.1'},
      'errors': [
        {'status': status, 'code': code, 'title': 'Title of $code'},
      ],
    };
