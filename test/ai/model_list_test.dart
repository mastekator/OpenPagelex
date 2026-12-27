import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/model_list.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/models.dart';

import '../helpers.dart';

ModelList? _parseBody(AiProvider provider, String body) =>
    parseModelList(body, (entry, name) => isFitForAi(provider, entry, name));

ModelList? _parse(AiProvider provider, Object json) =>
    _parseBody(provider, jsonEncode(json));

/// A list of [names] in the form OpenAI and Anthropic use.
ModelList _named(
  List<String> names, [
  AiProvider provider = AiProvider.openai,
]) => _parse(provider, {
  'data': [
    for (final name in names) {'id': name},
  ],
})!;

void main() {
  test('Google: only models that write and have no unfit word', () {
    Map<String, Object> model(String name, [List<String>? methods]) => {
      'name': 'models/$name',
      'version': '001',
      'displayName': 'Made up',
      'inputTokenLimit': 1000,
      'supportedGenerationMethods': ?methods,
    };
    const writes = ['generateContent', 'countTokens'];
    final list = _parse(AiProvider.google, {
      'models': [
        model('gemini-3.1-flash-lite', writes),
        model('gemini-4-neon', writes),
        model('gemini-4-carbon', writes),
        model('gemini-helium', writes),
        // Nothing is said about what it does.
        model('gemini-3.1-pro-preview'),
        model('livelyric-1', writes),
        model('text-counter', ['countTokens']),
        for (final part in AiProvider.google.unfit)
          model('gemini-9-$part-preview', writes),
      ],
      'nextPageToken': 'more',
    })!;
    expect(list.fit, [
      'gemini-4-carbon',
      'gemini-4-neon',
      'gemini-3.1-flash-lite',
      'gemini-3.1-pro-preview',
      'gemini-helium',
      'livelyric-1',
    ]);
    expect(list.all, hasLength(7 + AiProvider.google.unfit.length));
    expect(list.all, contains('gemini-9-computer-use-preview'));
  });

  test('Anthropic: only models that see photos and follow a schema', () {
    Map<String, Object?> model(String id, Object? capabilities) => {
      'id': id,
      'capabilities': capabilities,
      'display_name': 'Made up',
      'type': 'model',
    };
    Map<String, Object?> able({bool? image = true, bool? schema = true}) => {
      'batch': {'supported': false},
      'image_input': {'supported': image},
      'structured_outputs': {'supported': schema},
    };
    final list = _parse(AiProvider.anthropic, {
      'data': [
        model('claude-old-3', able()),
        model('claude-old-4', able(image: null, schema: null)),
        model('claude-blind', able(image: false)),
        model('claude-free-form', able(schema: false)),
        model('claude-unknown', null),
        model('claude-other', {
          'image_input': null,
          'structured_outputs': null,
        }),
      ],
      'first_id': 'first',
      'has_more': true,
      'last_id': 'last',
    })!;
    expect(list.fit, [
      'claude-old-4',
      'claude-old-3',
      'claude-other',
      'claude-unknown',
    ]);
    expect(list.all, containsAll(['claude-blind', 'claude-free-form']));
  });

  test('OpenAI: no unfit word, except in names given by the user', () {
    Map<String, Object?> model(String id) => {
      'id': id,
      'object': 'model',
      'created': 1686935002,
      'owned_by': 'openai',
      'shutdown_date': null,
    };
    const own = 'ft:gpt-6-luna-2026-08-12:my-audio-club:pro-image:Bq7xT2Lm';
    final list = _parse(AiProvider.openai, {
      'object': 'list',
      'has_more': false,
      'data': [
        model('gpt-6-luna'),
        model('gpt-6.3-astra'),
        model('o4-mini'),
        model(own),
        model('gpt-prologue'),
        model('dall-e'),
        for (final part in AiProvider.openai.unfit) model('gpt-5-$part'),
      ],
    })!;
    expect(list.fit, [
      own,
      'gpt-6.3-astra',
      'gpt-6-luna',
      'gpt-prologue',
      'o4-mini',
    ]);
    expect(list.all, contains('dall-e'));
  });

  test('what is not understood is skipped', () {
    final list = _parse(AiProvider.google, {
      'models': [
        null,
        'gemini-1',
        7,
        <Object>[],
        <String, Object>{},
        {'name': 5},
        {'name': 'models/'},
        {'name': 'tuned/other'},
        {'name': 'models/two words'},
        {'name': 'models/gemini-4', 'supportedGenerationMethods': 'odd'},
        {'name': 'models/gemini-4'},
      ],
    })!;
    expect(list.fit, ['gemini-4']);
    expect(list.all, {'gemini-4'});
  });

  test('an answer without a single model is not a list', () {
    for (final body in [
      '',
      '<html>',
      'null',
      '[]',
      '{}',
      '{"data":[]}',
      '{"models":[]}',
      '{"models":"none"}',
      '{"data":[{"title":"x"},3]}',
    ]) {
      for (final provider in AiProvider.values) {
        expect(_parseBody(provider, body), isNull, reason: body);
      }
    }
  });

  test('a list may have no fitting model', () {
    final list = _named(['whisper-1', 'gpt-audio']);
    expect(list.fit, isEmpty);
    expect(list.all, hasLength(2));
  });

  test('newer versions and later dates come first', () {
    expect(
      [
        'gpt-6-luna',
        'o4-mini',
        'gpt-6.2-sol',
        'gpt-6',
        'gpt-4o-2024-08-06',
        'gpt-4o-2024-11-20',
        'gpt-10',
      ]..sort(compareModels),
      [
        'gpt-10',
        'gpt-6.2-sol',
        'gpt-6',
        'gpt-6-luna',
        'gpt-4o-2024-11-20',
        'gpt-4o-2024-08-06',
        'o4-mini',
      ],
    );
  });

  test('a model is gone when neither it nor its dated version is there', () {
    final list = _named([
      'claude-a-2026-01-01',
      'claude-b-20260101',
      'claude-c-3',
      'whisper-1',
    ]);
    expect(isGone(list, 'claude-a'), isFalse);
    expect(isGone(list, 'claude-b'), isFalse);
    expect(isGone(list, 'claude-c-3'), isFalse);
    expect(isGone(list, 'whisper-1'), isFalse, reason: 'before the filter');
    expect(isGone(list, 'claude-c'), isTrue);
    expect(isGone(list, 'claude'), isTrue);
  });

  group('the choice', () {
    ({AiProvider provider, String model}) chosen({
      String? provider,
      String? model,
    }) => chosenAi(
      newStore()
        ..setSetting(Setting.provider, provider)
        ..setSetting(Setting.model, model),
    );
    final google = AiProvider.google.models;

    test('nothing or an unknown provider gives the first model', () {
      expect(chosen(), (provider: AiProvider.google, model: google.first));
      expect(chosen(provider: 'openai').model, AiProvider.openai.models.first);
      expect(chosen(provider: 'made-up', model: 'made-up-1'), (
        provider: AiProvider.google,
        model: google.first,
      ));
    });

    test('a model recommended for another provider is not used', () {
      for (final model in google) {
        expect(
          chosen(provider: 'anthropic', model: model).model,
          AiProvider.anthropic.models.first,
        );
      }
      expect(chosen(model: 'gpt-6-luna').model, google.first);
    });

    test('any other name is kept as it is', () {
      expect(chosen(model: google.last).model, google.last);
      expect(chosen(model: 'made-up-1').model, 'made-up-1');
      expect(chosen(provider: 'openai', model: 'ft:a:b').model, 'ft:a:b');
    });
  });
}
