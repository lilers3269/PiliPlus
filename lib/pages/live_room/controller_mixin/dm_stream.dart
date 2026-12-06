part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveDMStreamMixin
    on
        GetxController,
        _LiveDMTrimMixin,
        _LiveSCMixin,
        _LiveDMMixin,
        _LiveBlockMixin {
  LiveMessageStream? _msgStream;
  LiveMessageStream? get msgStream => _msgStream;

  late final headerKey = GlobalKey<TimeBatteryMixin>();
  late final RxString title = ''.obs;
  late final RxnString onlineCount = RxnString();
  late final RxnString watchedShow = RxnString();
  Widget get watchedWidget => Obx(() {
    if (watchedShow.value case final watchedShow?) {
      return Text(
        watchedShow,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.white,
        ),
      );
    }
    return const SizedBox.shrink();
  });

  void startLiveMsgStream() {
    if (messages.isEmpty) {
      prefetchDM();
      if (showSuperChat) getSuperChatMsg();
    }
    if (_msgStream != null) {
      return;
    }
    if (dmInfo != null) {
      initDm(dmInfo!);
      return;
    }
    LiveHttp.liveRoomGetDanmakuToken(roomId: roomId).then((res) {
      if (res case Success(:final response)) {
        initDm(dmInfo = response);
      }
    });
  }

  Future<void> initDm(LiveDmInfoData info) async {
    if (info.hostList.isEmpty) return;
    _msgStream =
        LiveMessageStream(
            streamToken: info.token,
            roomId: roomId,
            uid: Accounts.heartbeat.mid,
            servers: info.hostList
                .map((host) => 'wss://${host.host}:${host.wssPort}/sub')
                .toList(),
          )
          ..addEventListener(_danmakuListener)
          ..init();
  }

  void addDm(dynamic msg, [DanmakuContentItem<DanmakuExtra>? item]) {
    _trimDm();

    if (plPlayerController.showDanmaku) {
      if (item != null && plPlayerController.enableShowLiveDanmaku.value) {
        danmakuController?.addDanmaku(item);
      }
      if (autoScroll && !disableAutoScroll.value) {
        messages.add(msg);
        scrollToBottom();
        return;
      }
    }

    messages.addOnly(msg);
  }

  List<DanmakuContentPart>? _buildDanmakuParts(
    String msg,
    BaseEmote? uemote,
    Map<String, BaseEmote>? emots,
  ) {
    if (uemote != null && uemote.url.isNotEmpty) {
      return [
        DanmakuContentPart.image(
          uemote.url.http2https,
          fallbackText: msg,
          aspectRatio: uemote.aspectRatio,
          scale: 1.5,
        ),
      ];
    }
    if (emots == null || emots.isEmpty) {
      return null;
    }
    final keys = emots.keys.where((k) => k.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (keys.isEmpty) {
      return null;
    }
    final regExp = RegExp(keys.map(RegExp.escape).join('|'));
    final parts = <DanmakuContentPart>[];
    bool hasImage = false;
    msg.splitMapJoin(
      regExp,
      onMatch: (match) {
        final key = match[0]!;
        final emote = emots[key];
        if (emote != null && emote.url.isNotEmpty) {
          hasImage = true;
          parts.add(
            DanmakuContentPart.image(
              emote.url.http2https,
              fallbackText: key,
              aspectRatio: emote.aspectRatio,
              scale: 1.3,
            ),
          );
        } else {
          parts.add(DanmakuContentPart.text(key));
        }
        return '';
      },
      onNonMatch: (nonMatchStr) {
        if (nonMatchStr.isNotEmpty) {
          parts.add(DanmakuContentPart.text(nonMatchStr));
        }
        return '';
      },
    );
    return hasImage ? parts : null;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _danmakuListener(dynamic obj) {
    try {
      // logger.i(' 原始弹幕消息 ======> ${jsonEncode(obj)}');
      switch (obj['cmd']) {
        case final String cmd when cmd.startsWith('DANMU_MSG'):
          final info = obj['info'];
          final first = info[0];
          final content = first[15];
          final user = content['user'];
          // final midHash = first[7];
          final uid = user['uid'] as int;
          final String msg = info[1].toString();
          if (isBlocked(msg, uid)) {
            return;
          }
          final Map<String, dynamic> extra = jsonDecode(content['extra']);
          final name = user['base']['name'];
          BaseEmote? uemote;
          if (first[13] case Map<String, dynamic> map) {
            final parsed = BaseEmote.fromJson(map);
            if (parsed.url.isNotEmpty) {
              uemote = parsed;
            }
          }
          Map<String, BaseEmote>? emots;
          if (extra['emots'] case Map<String, dynamic> map when map.isNotEmpty) {
            final parsed = <String, BaseEmote>{};
            for (final entry in map.entries) {
              if (entry.key.isNotEmpty && entry.value is Map<String, dynamic>) {
                final emote = BaseEmote.fromJson(
                  entry.value as Map<String, dynamic>,
                );
                if (emote.url.isNotEmpty) {
                  parsed[entry.key] = emote;
                }
              }
            }
            if (parsed.isNotEmpty) {
              emots = parsed;
            }
          }
          final checkInfo = info[9];
          final liveExtra = LiveDanmaku(
            id: extra['id_str'],
            mid: uid,
            dmType: extra['dm_type'],
            ts: checkInfo['ts'],
            ct: checkInfo['ct'],
          );
          Owner? reply;
          final replyMid = extra['reply_mid'];
          if (replyMid != null && replyMid != 0) {
            reply = Owner(
              mid: replyMid,
              name: extra['reply_uname'],
            );
          }
          final parts = _buildDanmakuParts(msg, uemote, emots);
          addDm(
            DanmakuMsg(
              name: name,
              text: msg,
              emots: emots,
              uemote: uemote,
              extra: liveExtra,
              reply: reply,
              medalInfo: GlobalData().showMedal
                  ? UinfoMedal.lightMedal(user['medal'])
                  : null,
            ),
            DanmakuContentItem(
              msg,
              color: DanmakuOptions.blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(extra['color']),
              type: DmUtils.getPosition(extra['mode']),
              // extra['send_from_me'] is invalid
              selfSend: isMainLogin && uid == mid,
              parts: parts,
              extra: liveExtra,
            ),
          );
          break;
        case 'SUPER_CHAT_MESSAGE' when showSuperChat:
          final item = SuperChatItem.fromJson(obj['data'], roomId);
          superChatMsg.insert(0, item);
          addDm(item);
          if (!enableFSSC) return;
          if (Platform.isAndroid && AndroidHelper.isPipMode) return;
          if (plPlayerController.showDanmaku &&
              (isFullScreen || plPlayerController.isDesktopPip)) {
            fsSC.value = item.copyWith(
              endTime: math.min(
                item.endTime,
                DateTime.now().millisecondsSinceEpoch ~/ 1000 + 10,
              ),
            );
          }
          break;
        // case 'SUPER_CHAT_MESSAGE_DELETE' when showSuperChat:
        //   if (obj['roomid'] == roomId) {
        //     final ids = obj['data']?['ids'] as List?;
        //     if (ids != null && ids.isNotEmpty) {
        //       if (superChatType == .valid) {
        //         superChatMsg.removeWhere((e) => ids.contains(e.id));
        //       } else {
        //         bool? refresh;
        //         for (final id in ids) {
        //           if (superChatMsg.firstWhereOrNull((e) => e.id == id)
        //               case final item?) {
        //             item.deleted = true;
        //             refresh ??= true;
        //           }
        //         }
        //         if (refresh ?? false) {
        //           superChatMsg.refresh();
        //         }
        //       }
        //     }
        //   }
        case 'WATCHED_CHANGE':
          watchedShow.value = obj['data']['text_large'];
          break;
        case 'ONLINE_RANK_COUNT':
          onlineCount.value = NumUtils.numFormat(obj['data']['count']);
          break;
        case 'ROOM_CHANGE':
          title.value = obj['data']['title'];
          break;
        case 'MESSAGEBOX_USER_MEDAL_CHANGE':
          if (kDebugMode) {
            debugPrint(Utils.jsonEncoder.convert(obj));
          }
          if (isMainLogin) {
            final json = obj['data']['uinfo_medal'];
            final updateRuid = json['ruid'];
            final medalRuid = medal.rawValue?.ruid;
            if (medalRuid == updateRuid ||
                (medalRuid == null && updateRuid == ruid)) {
              medal.value = .fromJson(json);
            }
          }
          break;
      }
    } catch (e, s) {
      if (kDebugMode) {
        Utils.reportError(e, s);
      }
    }
  }

  void stopLiveMsgStream() {
    _msgStream?.close();
    _msgStream = null;
  }
}
