import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/api.dart';
import 'package:hobo/data/cache_store.dart';
import 'package:hobo/data/cookie_vault.dart';
import 'package:hobo/data/follow_tags.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/repo.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _visitor = 'SUB=guest; SUBP=guest_p';
const _aMobile = 'SUB=subA; SUBP=subpA; ALF=alfA';
const _bMobile = 'SUB=subB; SUBP=subpB; ALF=alfB';
const _aTable = {
  '.weibo.cn': 'SUB=subA\nSUBP=subpA\nALF=alfA',
  '.weibo.com': 'XSRF-TOKEN=xsrfA',
};
const _bTable = {
  '.weibo.cn': 'SUB=subB\nSUBP=subpB\nALF=alfB',
  '.weibo.com': 'XSRF-TOKEN=xsrfB',
};
const _favorite = Status(
  id: 'fav-local',
  mid: 'fav-local',
  textHtml: '跨账号收藏',
  createdAt: '',
  source: '',
);

late final _Loopback _loopback;

void main() {
  // 先在覆盖区之外创建回环客户端。
  _loopback = _Loopback();
  tearDownAll(() => _loopback.client.close(force: true));

  _race('A→B：旧代的 A 续期不写入 B', (h) async {
    final (pending, request) = await h.get();
    await h.repo.switchAccount(h.b);
    await h.reply(request, ['SUB=staleA; Domain=.weibo.cn; Path=/']);
    await pending;
    await h.check('2002', [h.a, h.b]);
  });

  _race('A→B→A：切回同一凭据也拒绝旧代应答', (h) async {
    final (pending, request) = await h.get();
    await h.repo.switchAccount(h.b);
    await h.repo.switchAccount(h.a);
    expect(h.repo.cookie(), h.a.cookie);
    await h.reply(request, ['SUB=oldGeneration; Domain=.weibo.cn; Path=/']);
    await pending;
    await h.check('1001', [h.a, h.b]);
  });

  _race('A→退出访客：旧代 ALF 不写入访客', (h) async {
    final (pending, request) = await h.get();
    await h.repo.logout();
    await h.reply(request, ['ALF=late; Domain=.weibo.cn; Path=/']);
    await pending;
    await h.check(null, [h.a, h.b]);
  });

  _race('同账号并行：先收 SUB 再接 ALF 时两者都保留', (h) async {
    final (first, firstRequest) = await h.get();
    final (second, secondRequest) = await h.get();
    await h.reply(secondRequest, ['SUB=fresh; Domain=.weibo.cn; Path=/']);
    await second;
    await h.reply(firstRequest, ['ALF=late; Domain=.weibo.cn; Path=/']);
    await first;
    final renewedA = _account('1001', 'SUB=fresh; SUBP=subpA; ALF=late', {
      '.weibo.cn': 'SUB=fresh\nSUBP=subpA\nALF=late',
      '.weibo.com': 'XSRF-TOKEN=xsrfA',
    });
    await h.check('1001', [renewedA, h.b]);
  });

  _race('桌面域最后一条 XSRF 过期时只移除桌面域', (h) async {
    final cookie = CookieVault.desktopAuthHeader(h.a.cookies, 'weibo.com');
    final (pending, request) = await h.get(host: 'weibo.com', cookie: cookie);
    await h.reply(request, [
      'XSRF-TOKEN=; Domain=.weibo.com; Path=/; Max-Age=0',
    ]);
    await pending;
    final mobileA = _account('1001', _aMobile, {
      '.weibo.cn': 'SUB=subA\nSUBP=subpA\nALF=alfA',
    });
    await h.check('1001', [mobileA, h.b]);
  });

  const desktop = 'SUB=desk; XSRF-TOKEN=old';
  _race(
    '只有桌面域 SUB 的账号续期后仍可用',
    (h) async {
      final (pending, request) = await h.get(host: 'weibo.com');
      await h.reply(request, ['XSRF-TOKEN=new; Domain=.weibo.com']);
      await pending;
      final renewed = _account('1001', 'SUB=desk; XSRF-TOKEN=new', {
        '.weibo.com': 'SUB=desk\nXSRF-TOKEN=new',
      });
      await h.check('1001', [renewed, h.b]);
    },
    a: _account('1001', desktop, const {
      '.weibo.com': 'SUB=desk\nXSRF-TOKEN=old',
    }),
  );

  _race('移动端唯一 SUB 过期后降级，重开不复活', (h) async {
    final (pending, request) = await h.get();
    await h.reply(request, ['SUB=; Domain=.weibo.cn; Path=/; Max-Age=0']);
    await pending;
    await h.check(null, [h.b]);
    // 读接口会隐藏失效账号，还要确保不是靠过滤把残留的旧值藏起来。
    for (final name in ['session.json', 'accounts.json']) {
      final raw = await File('${h.dir.path}/$name').readAsString();
      expect(raw, isNot(contains('SUB=subA')));
    }
  }, a: _account('1001', 'SUB=subA', const {'.weibo.cn': 'SUB=subA'}));

  _race('访客续期后失效，清除本地凭据且拒绝迟到的续期', (h) async {
    await h.repo.enterLocalMode();
    final (first, req) = await h.get();
    await h.reply(req, ['SUB=fresh; Domain=.weibo.cn']);
    await first;
    expect(h.repo.visitorCookie, contains('SUB=fresh'));
    final (old, oldRequest) = await h.get();
    final (pending, request) = await h.get();
    await h.reply(request, ['SUB=gone; Max-Age=0; Domain=.weibo.cn']);
    await pending;
    await h.reply(oldRequest, ['SUB=stale; Domain=.weibo.cn']);
    await old;
    await h.check(null, [h.a, h.b], visitor: '');
  });

  _race('重新领取访客身份后，丢弃上一个访客的迟到续期', (h) async {
    await h.repo.enterLocalMode();
    final (old, oldRequest) = await h.get();
    final pending = h.repo.detail('123', force: true);
    final rejected = await h.next(cookie: _visitor);
    await h.reply(rejected, [], body: '{"ok":-100}');
    final registration = await h.next();
    await h.reply(registration, [], body: '{"data":{"sub":"replacement"}}');
    final retry = await h.next(cookie: 'SUB=replacement');
    await h.reply(retry, [], body: '{"ok":1}');
    await pending;
    await h.reply(oldRequest, ['SUB=stale; Domain=.weibo.cn']);
    await old;
    await h.check(null, [h.a, h.b], visitor: 'SUB=replacement');
  });

  _race('重建 Repo 后旧回包不能写入共用的 Store', (h) async {
    final (pending, request) = await h.get();
    final replacement = Repo(
      store: h.store,
      settings: h.repo.settings,
      followTags: FollowTags(h.store),
    );
    addTearDown(replacement.dispose);
    await replacement.switchAccount(h.b);
    await h.reply(request, ['SUB=stale; Domain=.weibo.cn']);
    await pending;
    await h.store.flushWrites();
    expect((await Store.open(h.dir)).session()?.cookie, h.b.cookie);
  });

  _race('新账号登录验证失败不污染当前旧账号', (h) async {
    final pending = h.repo.loginWithCookie('SUB=candidate');
    final request = await h.next(cookie: 'SUB=candidate');
    await h.reply(request, [
      'SUB=candidate_refresh; Domain=.weibo.cn; Path=/',
    ], body: '{"data":{"login":false}}');
    expect(await pending, isNull);
    await h.check('1001', [h.a, h.b]);
  });

  _race('缓存读取期间 A→B→A 的旧代应答仍被拒绝', (h) async {
    final cache = _BlockingCache();
    Api.cache = cache;
    final pending = Api.get(
      'https://m.weibo.cn/api/race/cache',
      h.repo.cookie(),
    );
    await cache.started.future;
    await h.repo.switchAccount(h.b);
    await h.repo.switchAccount(h.a);
    cache.miss.complete(null);
    final request = await h.next(cookie: h.a.cookie);
    await h.reply(request, [
      'SUB=oldGeneration; Domain=.weibo.cn; Path=/',
    ], body: '{"ok":1}');
    await pending;
    await h.check('1001', [h.a, h.b]);
  });
}

void _race(String name, Future<void> Function(_Fixture) body, {Account? a}) =>
    test(name, () {
      return HttpOverrides.runZoned(() async {
        final h = _Fixture(a);
        await h.open();
        try {
          await body(h);
        } finally {
          await h.close();
        }
      }, createHttpClient: (_) => _loopback);
    });

Account _account(String uid, String cookie, Map<String, String> cookies) =>
    Account(
      uid: uid,
      name: '测试$uid',
      avatar: '',
      cookie: cookie,
      cookies: cookies,
    );

class _Fixture {
  _Fixture(Account? account)
    : a = account ?? _account('1001', _aMobile, _aTable);

  final Account a;
  final b = _account('2002', _bMobile, _bTable);
  late final Directory dir;
  late final HttpServer server;
  late final StreamIterator<HttpRequest> requests;
  late final Store store;
  late final Repo repo;

  Future<void> open() async {
    Api.cache = null;
    dir = await Directory.systemTemp.createTemp('hobo_cookie_race_');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _loopback.port = server.port;
    requests = StreamIterator(server);
    store = await Store.open(dir);
    store.saveVisitorCookie(_visitor);
    store.saveAccount(a);
    store.saveAccount(b);
    SharedPreferences.setMockInitialValues({});
    repo = Repo(
      store: store,
      settings: Settings(await SharedPreferences.getInstance()),
      followTags: FollowTags(store),
    );
    await repo.switchAccount(a);
    repo.toggleLocalFavorite(_favorite);
    await store.flushWrites();
  }

  Future<(Future<String>, HttpRequest)> get({
    String host = 'm.weibo.cn',
    String? cookie,
  }) async {
    final sent = cookie ?? repo.cookie();
    final pending = Api.getHtml('https://$host/race', sent);
    return (pending, await next(cookie: sent));
  }

  Future<HttpRequest> next({String? cookie}) async {
    expect(
      await requests.moveNext().timeout(const Duration(seconds: 3)),
      isTrue,
      reason: '没有等到预期请求',
    );
    final request = requests.current;
    if (cookie != null) {
      expect(
        _header(request.headers.value(HttpHeaders.cookieHeader) ?? ''),
        _header(cookie),
      );
    }
    await request.drain<void>();
    return request;
  }

  Future<void> reply(
    HttpRequest request,
    List<String> setCookies, {
    String body = 'ok',
  }) async {
    for (final value in setCookies) {
      request.response.headers.add(HttpHeaders.setCookieHeader, value);
    }
    request.response.headers.contentType = ContentType.json;
    request.response.write(body);
    await request.response.close();
  }

  Future<void> check(
    String? uid,
    List<Account> accounts, {
    String visitor = _visitor,
  }) async {
    await store.flushWrites();
    final reopened = await Store.open(dir);
    final reopenedRepo = Repo(
      store: reopened,
      settings: repo.settings,
      followTags: FollowTags(reopened),
    );
    final active = uid == null
        ? null
        : accounts.singleWhere((account) => account.uid == uid);
    final common = {
      'session': active == null ? null : _accountView(active),
      'visitor': _header(visitor),
      'favorites': const {'fav-local': true},
    };
    final wantRepo = {...common, 'request': _header(active?.cookie ?? visitor)};
    final wantStore = {...common, 'accounts': _accountViews(accounts)};
    final actual = {
      'memory': _repoView(repo),
      'store': _storeView(store),
      'disk': _storeView(reopened),
      'restart': _repoView(reopenedRepo),
    };
    reopenedRepo.dispose();
    expect(actual, {
      'memory': wantRepo,
      'store': wantStore,
      'disk': wantStore,
      'restart': wantRepo,
    });
  }

  Future<void> close() async {
    repo.dispose();
    Api.cache = null;
    await store.flushWrites();
    await requests.cancel();
    await server.close(force: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

Map<String, Object?> _repoView(Repo repo) => {
  'session': _sessionView(repo.session),
  'visitor': _header(repo.visitorCookie ?? ''),
  'request': _header(repo.cookie() ?? ''),
  'favorites': repo.localFavoriteIds,
};

Map<String, Object?> _storeView(Store store) => {
  'session': _sessionView(store.session()),
  'visitor': _header(store.visitorCookie() ?? ''),
  'accounts': _accountViews(store.accounts()),
  'favorites': {for (final s in store.favorites()) s.id: s.favorited},
};

List<Object>? _sessionView(Session? s) =>
    s == null ? null : [s.uid, _header(s.cookie), _table(s.cookies)];

List<Object> _accountView(Account a) => [
  a.uid,
  _header(a.cookie),
  _table(a.cookies),
];

List<List<Object>> _accountViews(Iterable<Account> accounts) => ([
  ...accounts,
]..sort((a, b) => a.uid.compareTo(b.uid))).map(_accountView).toList();

// 顺序不影响 Cookie 语义，但哪怕是空域也不能悄悄残留。
Map<String, List<String>> _table(Map<String, String> raw) => {
  for (final e in raw.entries) e.key: e.value.split('\n')..sort(),
};

String _header(String raw) => (CookieVault.parseHeader(raw)..sort()).join('; ');

class _BlockingCache extends Fake implements CacheStore {
  final started = Completer<void>();
  final miss = Completer<Map<String, dynamic>?>();
  @override
  Future<Map<String, dynamic>?> readAsync(String url, String? cookie) {
    started.complete();
    return miss.future;
  }

  @override
  void clear() {}
  @override
  void writeRaw(String url, String? cookie, String raw) {}
}

// Dio 会缓存 HttpClient；每例只把请求送到当次绑定的回环端口，保留真实拦截器。
class _Loopback extends Fake implements HttpClient {
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  late int port;
  @override
  Duration idleTimeout = const Duration(seconds: 10);
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri uri) => client.openUrl(
    method,
    Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: port,
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
    ),
  );
}
