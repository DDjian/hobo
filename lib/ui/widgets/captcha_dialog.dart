import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/repo.dart';

/// 关注太快时微博会回 `ok:0` + `error_type:captcha`，要求先过人机验证。
/// 官方 H5 的兜底做法是显示一张 `/api/captcha/show` 图片验证码，用户输入后
/// 把结果作为 `_code` 随原请求重发。这里做同一件事：返回用户输入的字符，
/// 取消返回 null；调用方拿着它重试原来的关注请求。
Future<String?> showHoboCaptchaDialog(
  BuildContext context, {
  String message = '请完成验证',
}) {
  final title = message.trim();
  return showFloatingDialog<String>(
    context: context,
    child: _CaptchaDialog(title: title.isEmpty ? '请完成验证' : title),
  );
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({required this.title});

  final String title;

  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  final TextEditingController _controller = TextEditingController();
  Uint8List? _image;
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await context.read<Repo>().captchaImage();
      if (!mounted || token != _request) return;
      setState(() {
        _image = Uint8List.fromList(bytes);
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || token != _request) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _submit() {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final Widget preview;
    if (_loading) {
      preview = const ActivityIndicator(size: 20);
    } else if (_image != null) {
      preview = Image.memory(
        _image!,
        height: 56,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => Text(
          '验证码加载失败，请换一张',
          style: AppTextStyle.footnote.of(context).copyWith(color: scheme.error),
        ),
      );
    } else {
      preview = Text(
        _error ?? '验证码加载失败',
        textAlign: TextAlign.center,
        style: AppTextStyle.footnote.of(context).copyWith(color: scheme.error),
      );
    }
    return AlertDialog(
      title: widget.title,
      showRim: false,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _loading ? null : _load,
          child: const Text('换一张'),
        ),
        TextButton(
          onPressed: _loading ? null : _submit,
          child: const Text('验证并重试'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: _loading ? null : _load,
            child: Container(
              height: 64,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: scheme.surfaceContainerHighest,
                shape: AppShape.all(AppCorner.sm),
              ),
              child: preview,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '看不清可以点图片或“换一张”',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 10,
            decoration: const InputDecoration(hintText: '输入图中字符'),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}
