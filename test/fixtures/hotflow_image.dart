// 真实样本：m.weibo.cn/comments/hotflow 的图片评论。
// 关键点是 `pics` 里只有一条视频占位（url 是 `&690`，请求 404），
// 真正的图在 `pic` 里。以前优先读 `pics` 就永远拿到那个 404 地址。
const imageComment = '''
{
  "id": "5367005964402716",
  "text": "原曲原唱还蛮好听的",
  "pic": {
    "pid": "0092j2IYgy1ij7ljfblb3j30j60tr7e4",
    "url": "https://wx1.sinaimg.cn/orj360/0092j2IYgy1ij7ljfblb3j30j60tr7e4.jpg",
    "size": "orj360",
    "geo": {"width": 360, "height": 558, "croped": false},
    "large": {
      "size": "large",
      "url": "https://wx1.sinaimg.cn/large/0092j2IYgy1ij7ljfblb3j30j60tr7e4.jpg",
      "geo": {"width": "690", "height": "1071", "croped": false}
    }
  },
  "pics": [{
    "pid": null,
    "url": "https://ss1.sinaimg.cn/orj360/&690",
    "size": "orj360",
    "geo": false,
    "large": {"size": "large", "url": "https://ss1.sinaimg.cn/large/&690", "geo": false},
    "duration": 0,
    "type": "video"
  }]
}
''';
