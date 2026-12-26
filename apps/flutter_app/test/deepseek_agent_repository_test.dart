import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/agent.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/deepseek_agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/services/deepseek_credentials.dart';
import 'package:sports_sigma_app/src/state/agent_controller.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'provides repeatable success, long, and failure mocks without a key',
    () async {
      final sports = LocalDaemonSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);

      DeepSeekAgentRepository mock(String scenario) {
        final repository = DeepSeekAgentRepository(
          credentials: DeepSeekCredentials(environmentKey: ''),
          sportsRepository: sports,
          mockScenario: scenario,
        );
        addTearDown(repository.dispose);
        return repository;
      }

      final success = mock('success');
      expect((await success.fetchModels()).single.id, 'sigma-fixed-mock');
      final successEvents = await success
          .sendMessage(
            sessionId: 'mock-success',
            prompt: '回归成功',
            modelId: 'sigma-fixed-mock',
          )
          .toList();
      expect(
        successEvents.whereType<AgentTokenDeltaEvent>().single.delta,
        contains('固定演示回复（未调用真实模型）'),
      );
      expect(successEvents.whereType<AgentDoneEvent>(), hasLength(1));

      final longEvents = await mock('long')
          .sendMessage(
            sessionId: 'mock-long',
            prompt: '回归长答',
            modelId: 'sigma-fixed-mock',
          )
          .toList();
      final longDeltas = longEvents.whereType<AgentTokenDeltaEvent>().toList();
      expect(longDeltas.length, greaterThan(10));
      expect(
        longDeltas.map((event) => event.delta).join().length,
        greaterThan(3000),
      );
      expect(longEvents.whereType<AgentDoneEvent>(), hasLength(1));

      await expectLater(
        mock('failure')
            .sendMessage(
              sessionId: 'mock-failure',
              prompt: '回归失败',
              modelId: 'sigma-fixed-mock',
            )
            .toList(),
        throwsA(
          isA<AgentRequestException>().having(
            (error) => error.message,
            'message',
            contains('本地回归模拟'),
          ),
        ),
      );
    },
  );

  test(
    'streams text and shows an approval for an existing sample workout',
    () async {
      final requestPayload = Completer<Map<String, dynamic>>();
      final server = await _serve((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/chat/completions');
        expect(request.headers.value('authorization'), 'Bearer test-key');
        requestPayload.complete(
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>,
        );
        final response = request.response;
        response.headers.contentType = ContentType('text', 'event-stream');
        _writeChoice(response, {'content': '已读取训练数据。'});
        _writeChoice(response, {
          'tool_calls': [
            {
              'index': 0,
              'function': {
                'name': 'propose_training_change',
                'arguments': '{"plan_update":{"event_id":"evt_20261213_plan",',
              },
            },
          ],
        });
        _writeChoice(response, {
          'tool_calls': [
            {
              'index': 0,
              'function': {'arguments': '"planned_load":45}}'},
            },
          ],
        }, finishReason: 'tool_calls');
        response.write('data: [DONE]\n\n');
        await response.close();
      });

      final sports = LocalDaemonSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);
      final agent = _repository(server, sports);

      final events = await agent
          .sendMessage(
            sessionId: 'run',
            prompt: '把周日的计划负荷调整为 45。',
            modelId: DeepSeekAgentRepository.modelId,
            contexts: const [
              AgentContextChip(
                type: AgentContextType.week,
                id: '2026-12-07',
                label: '本周',
              ),
            ],
            history: [
              AgentMessage(
                id: 'prior',
                role: AgentMessageRole.assistant,
                content: '',
                createdAt: DateTime(2026, 12, 7),
                insightCards: const [
                  CoachInsightCardData(
                    category: InsightCategory.highlight,
                    headline: '上一轮结论',
                    body: '上一轮只有卡片。',
                  ),
                ],
              ),
            ],
          )
          .toList();

      final payload = await requestPayload.future;
      expect(payload['model'], 'deepseek-flash');
      expect(payload['stream'], true);
      final messages = payload['messages'] as List<dynamic>;
      expect(messages[1]['content'], contains('上一轮只有卡片。'));
      final current = jsonDecode(messages.last['content'] as String);
      final context = current['local_training_context'].first;
      expect(context['week_start'], '2026-12-07');
      expect(context['comparison']['load']['current'], 512);
      expect(context['actual_load'], 512);
      expect(context['planned_load'], 560);
      expect(context['load_minus_plan'], -48);

      expect(events.whereType<AgentTokenDeltaEvent>().single.delta, '已读取训练数据。');
      expect(
        events
            .whereType<AgentReferencesEvent>()
            .single
            .references
            .single
            .deepLink,
        'sportsapp://weeks/2026-12-07',
      );
      final approval = events
          .whereType<AgentApprovalRequiredEvent>()
          .single
          .approval;
      expect(approval.status, ApprovalStatus.pending);
      expect(approval.targetEventId, 'evt_20261213_plan');
      expect(approval.targetDate, '2026-12-13');
      expect(approval.params, {'planned_load': 45});
      expect(approval.expectedValues, {'planned_load': 80});
      expect(events.last, isA<AgentDoneEvent>());
      final week = (await sports.fetchWeekDeepDive('2026-12-07')).week;
      final untouched = week.days.last.plannedEvents.single;
      expect(untouched.plannedLoad, 80);
    },
  );

  test('returns an actionable error for a rejected key', () async {
    final server = await _serve((request) async {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.write('provider response is omitted from the UI');
      await request.response.close();
    });
    final sports = LocalDaemonSportsRepository();
    addTearDown(sports.dispose);
    final agent = _repository(server, sports);

    await expectLater(
      agent.sendMessage(
        sessionId: 'run',
        prompt: '你好',
        modelId: DeepSeekAgentRepository.modelId,
      ),
      emitsError(
        isA<AgentRequestException>().having(
          (error) => error.message,
          'message',
          contains('请在设置中检查'),
        ),
      ),
    );
  });

  test(
    'sends an exact day and selected activity without the rest of the week',
    () async {
      final requestPayload = Completer<Map<String, dynamic>>();
      final server = await _serve((request) async {
        requestPayload.complete(
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>,
        );
        final response = request.response;
        response.headers.contentType = ContentType('text', 'event-stream');
        _writeChoice(response, {'content': '已读取训练数据。'}, finishReason: 'stop');
        response.write('data: [DONE]\n\n');
        await response.close();
      });
      final sports = DevSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);
      final agent = _repository(server, sports);
      final events = await agent
          .sendMessage(
            sessionId: 'day-and-activity',
            prompt: '比较这一天和这次骑行。',
            modelId: DeepSeekAgentRepository.modelId,
            contexts: const [
              AgentContextChip(
                type: AgentContextType.day,
                id: '2026-12-08',
                label: '2026-12-08',
              ),
              AgentContextChip(
                type: AgentContextType.activity,
                id: 'act_20261210_vo2_ride',
                label: '间歇骑行',
              ),
            ],
          )
          .toList();
      final payload = await requestPayload.future;
      final messages = payload['messages'] as List<dynamic>;
      final current = jsonDecode(messages.last['content'] as String);
      final records = current['local_training_context'] as List<dynamic>;
      expect(records.map((record) => record['type']), ['day', 'activity']);
      expect(records.first['date'], '2026-12-08');
      expect(
        records.first['activities_on_date'].single['activity_id'],
        'act_20261208_threshold_run',
      );
      expect(records.first.containsKey('days'), isFalse);
      expect(records.last['activity_id'], 'act_20261210_vo2_ride');
      expect(records.last['intervals'], isNotEmpty);
      expect(current['selected_training_targets'], [
        {'type': 'day', 'date': '2026-12-08', 'load': 84},
        {
          'type': 'activity',
          'activity_id': 'act_20261210_vo2_ride',
          'title': records.last['title'],
          'date': '2026-12-10',
          'training_load': 92,
        },
      ]);
      expect(
        events.whereType<AgentReferencesEvent>().single.references.map(
          (ref) => ref.label,
        ),
        contains('2026-12-08'),
      );
    },
  );

  test('clearing context excludes prior messages and training from the next request', () async {
    final requests = <Map<String, dynamic>>[];
    final server = await _serve((request) async {
      requests.add(
        jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>,
      );
      final response = request.response;
      response.headers.contentType = ContentType('text', 'event-stream');
      _writeChoice(response, {'content': '已完成。'}, finishReason: 'stop');
      response.write('data: [DONE]\n\n');
      await response.close();
    });
    final sports = DevSportsRepository(simulatedDelay: Duration.zero);
    addTearDown(sports.dispose);
    final coach = AgentController(repository: _repository(server, sports));
    addTearDown(coach.dispose);
    await coach.initialize();
    coach.syncPrimaryContext(
      const AgentContextChip(
        type: AgentContextType.week,
        id: '2026-12-07',
        label: '训练周',
      ),
    );

    Future<void> ask(String text) async {
      final completed = Completer<void>();
      void finish() {
        if (!coach.isStreaming && !completed.isCompleted) completed.complete();
      }

      coach.addListener(finish);
      try {
        await coach.sendPrompt(text);
        await completed.future.timeout(const Duration(seconds: 10));
      } finally {
        coach.removeListener(finish);
      }
    }

    await ask('复盘我的训练周。');
    expect(
      jsonEncode(requests.first['messages']),
      contains('local_training_context'),
    );
    coach.clearThread(clearContexts: true);
    await ask('如何安排热身？');

    final messages = requests.last['messages'] as List<dynamic>;
    expect(messages, hasLength(2));
    expect(messages.last, {'role': 'user', 'content': '如何安排热身？'});
    expect(
      (requests.last['tools'] as List<dynamic>).map(
        (tool) => tool['function']['name'],
      ),
      ['query_training_history'],
    );
  });

  test(
    'fetches two months of running from a read tool and continues the reply',
    () async {
      final requests = <Map<String, dynamic>>[];
      final server = await _serve((request) async {
        final body = jsonDecode(
          await utf8.decoder.bind(request).join(),
        ) as Map<String, dynamic>;
        requests.add(body);
        final response = request.response;
        response.headers.contentType = ContentType('text', 'event-stream');
        if (requests.length == 1) {
          _writeChoice(response, {
            'tool_calls': [
              {
                'id': 'history_call_1',
                'index': 0,
                'function': {
                  'name': 'query_training_history',
                  'arguments': '{"sport":"running",',
                },
              },
            ],
          });
          _writeChoice(response, {
            'tool_calls': [
              {
                'index': 0,
                'function': {'arguments': '"recent_months":2}'},
              },
            ],
          }, finishReason: 'tool_calls');
        } else {
          _writeChoice(response, {
            'content': '## 最近两个月跑步\n\n训练趋势已计算。',
          }, finishReason: 'stop');
        }
        response.write('data: [DONE]\n\n');
        await response.close();
      });

      final sports = DevSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);
      final agent = DeepSeekAgentRepository(
        credentials: DeepSeekCredentials(environmentKey: 'test-key'),
        sportsRepository: sports,
        endpoint: Uri.parse('http://127.0.0.1:${server.port}/chat/completions'),
        now: () => DateTime(2026, 12, 7),
      );
      addTearDown(agent.dispose);
      final events = await agent
          .sendMessage(
            sessionId: 'history',
            prompt: '分析最近两个月的跑步训练趋势。',
            modelId: DeepSeekAgentRepository.modelId,
          )
          .toList();

      expect(requests, hasLength(2));
      final second = requests.last['messages'] as List<dynamic>;
      expect(second[2]['tool_calls'].single['id'], 'history_call_1');
      expect(second.last['role'], 'tool');
      expect(second.last['tool_call_id'], 'history_call_1');
      final result =
          jsonDecode(second.last['content'] as String) as Map<String, dynamic>;
      expect(result['start_date'], '2026-10-07');
      expect(result['end_date'], '2026-12-07');
      expect(result['sport'], 'running');
      final expected =
          (await sports.fetchActivityHistory('2026-10-07', '2026-12-07'))
              .activities
              .where((activity) => activity.sport == SportType.running)
              .toList();
      expect(result['totals']['count'], expected.length);
      expect(
        result['totals']['distance_km'],
        closeTo(
          expected.fold(0.0, (sum, activity) => sum + activity.distanceKm),
          0.01,
        ),
      );
      expect(result['weeks'], isNotEmpty);
      expect(
        result['first_half']['count'] + result['second_half']['count'],
        expected.length,
      );
      expect(
        (result['activities'] as List).every(
          (row) => row['sport'] == 'running',
        ),
        isTrue,
      );
      expect(
        events.whereType<AgentToolStartEvent>().single.toolName,
        'query_training_history',
      );
      expect(
        events.whereType<AgentTokenDeltaEvent>().single.delta,
        contains('## 最近两个月跑步'),
      );
      expect(events.whereType<AgentApprovalRequiredEvent>(), isEmpty);
    },
  );

  test('aborts a response while it is waiting for more tokens', () async {
    final server = await _serve((request) async {
      await request.drain<void>();
      final response = request.response;
      response.headers.contentType = ContentType('text', 'event-stream');
      response.bufferOutput = false;
      _writeChoice(response, {'content': '开始'});
      await response.flush();
    });
    final sports = LocalDaemonSportsRepository();
    addTearDown(sports.dispose);
    final agent = _repository(server, sports);
    final firstToken = Completer<void>();
    final ended = Completer<void>();
    final stream = agent
        .sendMessage(
          sessionId: 'run',
          prompt: '你好',
          modelId: DeepSeekAgentRepository.modelId,
        )
        .listen(
          (event) {
            expect(event, isA<AgentTokenDeltaEvent>());
            firstToken.complete();
          },
          onError: ended.completeError,
          onDone: ended.complete,
        );
    addTearDown(stream.cancel);

    await firstToken.future.timeout(const Duration(seconds: 3));
    await agent.abortGeneration('run');
    await ended.future.timeout(const Duration(seconds: 3));
  });
}

Future<HttpServer> _serve(Future<void> Function(HttpRequest) listener) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen(listener);
  return server;
}

DeepSeekAgentRepository _repository(
  HttpServer server,
  SportsRepository sports,
) {
  final agent = DeepSeekAgentRepository(
    credentials: DeepSeekCredentials(environmentKey: 'test-key'),
    sportsRepository: sports,
    endpoint: Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
      path: '/chat/completions',
    ),
  );
  addTearDown(agent.dispose);
  return agent;
}

void _writeChoice(
  HttpResponse response,
  Map<String, Object?> delta, {
  String? finishReason,
}) {
  final frame = jsonEncode({
    'choices': [
      {'delta': delta, 'finish_reason': finishReason},
    ],
  });
  response.add(utf8.encode('data: $frame\n\n'));
}
