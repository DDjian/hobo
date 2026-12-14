import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/api.dart';
import 'package:hobo/data/repo.dart';

void main() {
  test('error_type=captcha 的响应解析成需要验证', () {
    final verify = parseVerificationRequired({
      'ok': 0,
      'msg': '请完成验证',
      'error_type': 'captcha',
      'errno': '105',
    });
    expect(verify, isA<VerificationRequired>());
    expect(verify, isA<ApiException>());
    expect(verify!.message, '请完成验证');
    expect(verify.errno, '105');
  });

  test('老接口只有「请完成验证」文案也能识别', () {
    final verify = parseVerificationRequired({'ok': 0, 'msg': '请完成验证'});
    expect(verify, isNotNull);
    expect(verify!.message, '请完成验证');
  });

  test('普通失败不当成验证', () {
    expect(parseVerificationRequired({'ok': 0, 'msg': '操作频繁，请稍后再试'}), isNull);
  });

  test('成功响应不触发验证', () {
    expect(
      parseVerificationRequired({
        'ok': 1,
        'data': {'following': true},
      }),
      isNull,
    );
  });

  test('只回 data 的成功响应不触发验证', () {
    expect(
      parseVerificationRequired({
        'data': {'following': true},
      }),
      isNull,
    );
  });

  test('error_type=captcha 即使带了 data 也要求验证', () {
    final verify = parseVerificationRequired({
      'ok': 0,
      'msg': '',
      'error_type': 'captcha',
      'data': {'url': 'https://m.weibo.cn/'},
    });
    expect(verify, isNotNull);
    expect(verify!.message, '请完成验证');
  });
}
