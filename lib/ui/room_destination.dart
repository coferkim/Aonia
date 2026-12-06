import 'package:cupertino_ui/cupertino_ui.dart';

typedef NavItem = (IconData, IconData, String);

enum RoomDestination {
  recommend((CupertinoIcons.compass, CupertinoIcons.compass_fill, '推荐')),
  search((CupertinoIcons.search, CupertinoIcons.search, '搜索')),
  inbox((
    CupertinoIcons.bubble_left_bubble_right,
    CupertinoIcons.bubble_left_bubble_right_fill,
    '私信',
  )),
  profile((CupertinoIcons.person, CupertinoIcons.person_fill, '主页')),
  fm((CupertinoIcons.heart, CupertinoIcons.heart_fill, '个人心动')),
  charts((CupertinoIcons.chart_bar, CupertinoIcons.chart_bar_fill, '排行榜')),
  podcasts((
    CupertinoIcons.antenna_radiowaves_left_right,
    CupertinoIcons.antenna_radiowaves_left_right,
    '播客',
  )),
  recent((CupertinoIcons.clock, CupertinoIcons.clock_fill, '最近播放')),
  cloud((CupertinoIcons.cloud, CupertinoIcons.cloud_fill, '我的音乐云盘')),
  local((CupertinoIcons.folder, CupertinoIcons.folder_fill, '本地音乐')),
  localLiked((
    CupertinoIcons.suit_heart,
    CupertinoIcons.suit_heart_fill,
    '本地喜欢',
  ));

  const RoomDestination(this.item);
  final NavItem item;
  String get label => item.$3;
  static const mobile = [recommend, search, inbox, profile];
  static const desktop = [
    recommend,
    fm,
    charts,
    recent,
    cloud,
    local,
    localLiked,
  ];
}
