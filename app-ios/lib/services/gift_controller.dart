import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../models/gift.dart';
import '../models/room_state.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import 'benefits_service.dart';
import 'capture_log_service.dart';
import 'gift_catalog_service.dart';
import 'gift_video_cache.dart';

/// Owns the gift catalog, common gifts, sending/combos, effect playback and
/// the selected-exhibition lighting progress.
class GiftController extends ChangeNotifier {
  GiftController({
    required this.session,
    required this.benefits,
    required this.catalogService,
    this.roomController,
  });

  static const String commonPrefsKey = 'gift_common_v1';
  static const String exhibitPrefsKey = 'exhibit_lit_v1';
  static const String collectionPrefsKey = 'gift_collection_v1';
  static const String outfitsPrefsKey = 'gift_outfits_v1';
  static const String videoUrlsPrefsKey = 'gift_video_urls_v1';
  static const int maxCommon = 20;
  static const int exhibitPerFloor = 4;

  final SessionController session;
  final BenefitsService benefits;
  final GiftCatalogService catalogService;

  /// 直播间状态（用于送礼后累计榜单贡献值）；测试/部分场景可为 null。
  final RoomController? roomController;
  final Random _random = Random.secure();

  GiftCatalog? _catalog;
  bool _catalogLoading = false;
  String? _catalogError;
  List<String> _commonKeys = [];
  Map<String, int> _exhibitLit = {};
  final List<GiftSentRecord> _sentRecords = [];
  Set<String> _collectedKeys = {};
  List<String> _unlockedOutfits = [];
  GiftComboState? _combo;
  Timer? _comboTimer;
  final List<_ComboTap> _comboQueue = [];
  bool _comboDraining = false;

  /// 已在本地预扣、但服务器还没回执的钻石总额（用于回执对账，避免余额回跳）。
  int _pendingSpend = 0;
  GiftEffect? _effect;
  final List<GiftEffect> _effectQueue = [];
  Timer? _effectTimer;
  int _effectSeq = 0;
  int _effectGeneration = 0;
  bool _roomActive = true;
  final List<GiftBannerState> _banners = [];
  final Map<int, Timer> _bannerTimers = {};
  int _bannerSeq = 0;
  bool _disposed = false;
  final Map<String, String> _videoUrlCache = {};
  final Map<String, Future<String?>> _videoUrlInFlight = {};

  GiftCatalog? get catalog => _catalog;
  bool get catalogLoading => _catalogLoading;
  String? get catalogError => _catalogError;
  List<String> get commonKeys => List.unmodifiable(_commonKeys);
  Map<String, int> get exhibitLit => Map.unmodifiable(_exhibitLit);
  List<GiftSentRecord> get sentRecords => List.unmodifiable(_sentRecords);
  List<GiftItem> get allGiftItems =>
      _catalog?.allItems.toList(growable: false) ?? const [];
  int get collectedCount => _collectedKeys.length;
  bool isCollected(GiftItem gift) => _collectedKeys.contains(gift.key);
  List<String> get unlockedOutfits => List.unmodifiable(_unlockedOutfits);
  GiftComboState? get combo => _combo;

  /// 连击请求是否还有排队的/在途的发送（供长按连发节流使用）。
  bool get isComboSending => _comboDraining || _comboQueue.isNotEmpty;
  GiftEffect? get effect => _effect;
  List<GiftBannerState> get banners => List.unmodifiable(_banners);
  Map<String, String> get videoUrlCache => Map.unmodifiable(_videoUrlCache);

  Future<void> init() async {
    if (_catalog != null || _catalogLoading) return;
    _catalogLoading = true;
    _catalogError = null;
    notifyListeners();
    try {
      final catalog = await catalogService.load();
      _catalog = catalog;
      await _loadPrefs();
    } catch (e) {
      _catalogError = '礼物分类加载失败，点击重试';
    } finally {
      _catalogLoading = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    _catalog = null;
    await init();
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _commonKeys = List<String>.from(
        prefs.getStringList(commonPrefsKey) ?? const [],
      );
      _collectedKeys = Set<String>.from(
        prefs.getStringList(collectionPrefsKey) ?? const [],
      );
      _unlockedOutfits = List<String>.from(
        prefs.getStringList(outfitsPrefsKey) ?? const [],
      );
      final raw = prefs.getString(exhibitPrefsKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _exhibitLit = {
            for (final entry in decoded.entries)
              if (entry.value is num)
                '${entry.key}': (entry.value as num).toInt(),
          };
        }
      }
      final rawUrls = prefs.getString(videoUrlsPrefsKey);
      if (rawUrls != null) {
        final decoded = jsonDecode(rawUrls);
        if (decoded is Map) {
          var count = 0;
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is String && value.isNotEmpty && count < 200) {
              _videoUrlCache['${entry.key}'] = value;
              count += 1;
            }
          }
        }
      }
    } catch (_) {
      // Corrupt preferences fall back to defaults.
    }
  }

  Future<void> _saveVideoUrlCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entries = _videoUrlCache.entries.take(200);
      await prefs.setString(
        videoUrlsPrefsKey,
        jsonEncode({for (final e in entries) e.key: e.value}),
      );
    } catch (_) {
      // Persistence failures must not break playback.
    }
  }

  Future<void> _saveCommon() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(commonPrefsKey, _commonKeys);
    } catch (_) {
      // Persistence failures must not break the panel.
    }
  }

  Future<void> unlockOutfit(String name) async {
    if (name.isEmpty || _unlockedOutfits.contains(name)) return;
    _unlockedOutfits = [..._unlockedOutfits, name];
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(outfitsPrefsKey, _unlockedOutfits);
    } catch (_) {
      // Persistence failures must not break the panel.
    }
  }

  Future<void> _saveCollection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(collectionPrefsKey, _collectedKeys.toList());
    } catch (_) {
      // Persistence failures must not break the panel.
    }
  }

  Future<void> _saveExhibit() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(exhibitPrefsKey, jsonEncode(_exhibitLit));
    } catch (_) {
      // Persistence failures must not break the panel.
    }
  }

  bool isCommon(GiftItem gift) => _commonKeys.contains(gift.key);

  Future<void> toggleCommon(GiftItem gift) async {
    if (_commonKeys.contains(gift.key)) {
      _commonKeys = List.of(_commonKeys)..remove(gift.key);
    } else {
      if (_commonKeys.length >= maxCommon) return;
      _commonKeys = [..._commonKeys, gift.key];
    }
    notifyListeners();
    await _saveCommon();
  }

  String _newRequestId() {
    final micros = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'g_${micros}_$hex';
  }

  static const int _consumeMaxAttempts = 3;
  static const Duration _consumeRetryDelay = Duration(milliseconds: 400);

  /// 送礼扣钻：网络超时/响应异常时用同一个 request_id 自动重试（服务端按
  /// request_id 幂等返回同一回执，不会重复扣钻），避免把“待核对”状态抛给用户。
  Future<ConsumeReceipt> _consumeGiftWithRetry({
    required String token,
    required GiftItem gift,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    ApiException? lastError;
    for (var attempt = 0; attempt < _consumeMaxAttempts; attempt++) {
      try {
        return await benefits.consumeGift(
          token: token,
          giftName: gift.name,
          unitPrice: unitPrice,
          count: count,
          requestId: requestId,
        );
      } on ApiException catch (e) {
        if (e.code != 'NETWORK_ERROR' && e.code != 'BAD_RESPONSE') rethrow;
        lastError = e;
      } catch (_) {
        lastError = const ApiException('NETWORK_ERROR', '网络异常，请检查网络连接');
      }
      if (attempt < _consumeMaxAttempts - 1) {
        await Future<void>.delayed(_consumeRetryDelay * (attempt + 1));
      }
    }
    // 最后一次补查同一请求号的回执（lookup_only），确认服务端是否已扣钻。
    try {
      final existing = await benefits.lookupConsumeGift(
        token: token,
        giftName: gift.name,
        unitPrice: unitPrice,
        count: count,
        requestId: requestId,
      );
      if (existing != null) return existing;
    } catch (_) {
      // 补查也失败时按网络异常处理。
    }
    throw lastError ?? const ApiException('NETWORK_ERROR', '网络异常，请检查网络连接');
  }

  Future<ConsumeReceipt> sendGift(
    GiftItem gift, {
    int count = 1,
    bool startEffect = true,
    bool showBanner = true,
    int? comboCountOverride,
    bool comboBatch = false,
  }) async {
    final token = session.token;
    if (token == null || token.isEmpty) {
      throw const ApiException('UNAUTHORIZED', '请先登录');
    }
    if (count < 1) {
      throw const ApiException('INVALID_REQUEST', '赠送数量无效');
    }
    final unitPrice = gift.price ?? 0;
    final total = unitPrice * count;
    final requestId = _newRequestId();

    // 点击礼物本地立即处理：只检查本地钻石数并先扣本地钻石，不等服务器；
    // 只有礼物特效文件等资源才向服务器请求。连击批量发送的点击已在
    // sendCombo 里本地预扣过，这里不再重复扣。
    if (!comboBatch) {
      final balance = session.user?.diamonds ?? 0;
      if (total > 0 && balance < total) {
        throw const ApiException('INSUFFICIENT_DIAMONDS', '钻石余额不足');
      }
      if (total > 0) {
        _pendingSpend += total;
        unawaited(session.applyDiamonds(max(0, balance - total)));
        // 1.1.55：消耗的钻石累计为等级经验，达到阈值自动升级。
        unawaited(roomController?.addLevelExp(total) ?? Future<void>.value());
      }
    }

    // 乐观更新横幅/连击/特效：正常送礼物在点击当下立即生效（不等服务器）；
    // 连击批量发送时这些已由 sendCombo 在点击时更新过。
    final previousCombo = comboBatch ? null : _combo;
    final previousComboActive =
        previousCombo != null && !previousCombo.isExpired;
    Future<int?>? optimisticEffect;
    if (!comboBatch) {
      // 原版有特效礼物（大礼物）连击：切换到另一个有特效礼物时结束上一个
      // 礼物的连击（次数重置为 1），并丢弃旧礼物未播完/排队中的特效。
      final newEffectSession =
          gift.hasVideo &&
          (!previousComboActive || previousCombo.gift.key != gift.key);
      if (showBanner) {
        if (previousComboActive && previousCombo.gift.key != gift.key) {
          // 原版：切换礼物时旧礼物的横幅收起。
          _removeOtherBanners(gift.name);
        }
        final prospectiveCombo = newEffectSession
            ? 1
            : (previousComboActive ? previousCombo.comboCount + 1 : 1);
        _showBanner(requestId: requestId, gift: gift, count: prospectiveCombo);
      }
      // 乐观特效路径已由 startOptimisticEffect 在点击时清理旧会话，这里不能
      // 再清一次，否则会把刚起播的本次特效移除。
      if (newEffectSession && startEffect) {
        clearEffects();
      }
      final comboCount = newEffectSession
          ? 1
          : (previousComboActive ? previousCombo.comboCount + 1 : 1);
      _setCombo(
        GiftComboState(
          gift: gift,
          comboCount: comboCount,
          deadline: DateTime.now().add(GiftComboState.window),
        ),
      );
      if (startEffect) optimisticEffect = _startEffect(gift, comboCount);
    }

    late ConsumeReceipt receipt;
    try {
      receipt = await _consumeGiftWithRetry(
        token: token,
        gift: gift,
        unitPrice: unitPrice,
        count: count,
        requestId: requestId,
      );
    } catch (e) {
      _pendingSpend = max(0, _pendingSpend - total);
      final unauthorized = e is ApiException && e.code == 'UNAUTHORIZED';
      if (unauthorized) {
        // 登录态失效才回滚并抛给上层（触发重新登录）。
        if (!comboBatch) {
          if (total > 0) {
            final balance = session.user?.diamonds ?? 0;
            unawaited(session.applyDiamonds(balance + total));
          }
          if (showBanner) _removeBannerByRequest(requestId);
          if (optimisticEffect != null) {
            unawaited(
              optimisticEffect.then((id) {
                if (id != null) cancelEffectById(id);
              }),
            );
          }
          final current = _combo;
          if (current != null && current.gift.key == gift.key) {
            _setCombo(previousComboActive ? previousCombo : null);
          }
        }
        rethrow;
      }
      // 本地优先：网络/服务器同步失败不回滚本地扣钻、连击、横幅与特效，
      // 本地钻石数为准；充值时会通过 setDiamonds 与服务器对账。
      return ConsumeReceipt(
        requestId: requestId,
        giftName: gift.name,
        count: count,
        unitPrice: unitPrice,
        amount: total,
        afterBalance: session.user?.diamonds ?? 0,
      );
    }
    final confirmed = receipt;
    _pendingSpend = max(0, _pendingSpend - total);
    // 钻石以本地扣减为准，不再用服务器回执覆盖本地余额（避免回跳/覆盖
    // 本地多次扣减）；只在充值/后台改钻时与服务器同步。
    // 送礼成功后把自己的礼物消费额累计到主播贡献榜/观众席自己的分数上。
    final room = roomController;
    if (room != null && confirmed.amount > 0) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      try {
        room.update((s) {
          final entries = List<RankEntry>.from(s.ranks.entries);
          if (entries.isNotEmpty) {
            entries[0] = entries[0].copyWith(
              votes: entries[0].votes + confirmed.amount,
            );
          }
          var next = s.copyWith(ranks: s.ranks.copyWith(entries: entries));
          // 双人/四人 PK：自己送礼物增加左边红色血条分数；
          // PK 开始后前 15 秒内首次送礼享 2 倍加成（对齐 1.1.55）。
          if (next.isLivePkActiveAt(nowMs)) {
            final bonus = next.isPkBonusActiveAt(nowMs);
            final gain = confirmed.amount * (bonus ? 2 : 1);
            next = next.copyWith(
              teamPk: next.teamPk.copyWith(
                leftScore: next.teamPk.leftScore + gain,
              ),
              pkBonusConsumed: next.pkBonusConsumed || bonus,
            );
          } else if (next.dualPkEnabled) {
            // 团播双人PK：送礼物加左边（红方）分数，前 30 秒「双倍助力」内 ×2。
            final bonus = next.dualPkBonusRemainingSecondsAt(nowMs) > 0;
            final gain = confirmed.amount * (bonus ? 2 : 1);
            next = next.copyWith(
              dualPkLeftAmount: next.dualPkLeftAmount + gain,
            );
          }
          return next;
        });
      } catch (_) {
        // 榜单/PK 同步失败不影响送礼结果。
      }
    }
    _sentRecords.insert(
      0,
      GiftSentRecord(
        giftName: gift.name,
        imageAsset: gift.iconKey,
        count: confirmed.count,
        amount: confirmed.amount,
        time: DateTime.now(),
      ),
    );
    if (_collectedKeys.add(gift.key)) {
      await _saveCollection();
    }
    return confirmed;
  }

  /// 连击按钮点击（对齐原版 1.1.55）：
  /// - 本地先按单价检查并预扣钻石，够就立刻放行，不等服务器；
  /// - 次数、倒计时、横幅、礼物特效全部在点击当下乐观更新；
  /// - 点击先进队列，真正发请求时把队列里积压的连点合并成一次
  ///   consume-gift（count = 合并次数），一秒钟连点 10 次也能全部统计到。
  Future<bool> sendCombo() {
    final current = _combo;
    if (current == null || current.isExpired || _disposed) {
      _setCombo(null);
      return Future<bool>.value(false);
    }
    final gift = current.gift;
    final price = gift.price ?? 0;
    final balance = session.user?.diamonds ?? 0;
    if (price > 0 && balance < price) {
      cancelCombo();
      _dropPendingComboTaps();
      return Future<bool>.error(
        const ApiException('INSUFFICIENT_DIAMONDS', '钻石余额不足'),
      );
    }
    // 本地先扣钻石：不等服务器回执，点击立刻扣减并允许继续连击。
    if (price > 0) {
      _pendingSpend += price;
      unawaited(session.applyDiamonds(balance - price));
      // 1.1.55：连击消耗的钻石同样累计等级经验并自动升级。
      unawaited(roomController?.addLevelExp(price) ?? Future<void>.value());
    }
    final nextCount = current.comboCount + 1;
    _setCombo(
      GiftComboState(
        gift: gift,
        comboCount: nextCount,
        deadline: DateTime.now().add(GiftComboState.window),
      ),
    );
    // 原版：点击当下立刻更新横幅、排队特效，不等服务器回执。
    _showBanner(requestId: _newRequestId(), gift: gift, count: nextCount);
    if (gift.hasVideo) unawaited(_startEffect(gift, nextCount));
    final completer = Completer<bool>();
    _comboQueue.add(
      _ComboTap(
        gift: gift,
        comboCount: nextCount,
        price: price,
        completer: completer,
      ),
    );
    unawaited(_drainComboQueue());
    return completer.future;
  }

  /// 退回一组连击点击在本地预扣的钻石。
  void _refundComboTaps(Iterable<_ComboTap> taps) {
    var refund = 0;
    for (final tap in taps) {
      refund += tap.price;
    }
    if (refund <= 0) return;
    final balance = session.user?.diamonds ?? 0;
    unawaited(session.applyDiamonds(balance + refund));
  }

  /// 放弃尚未发出的连击点击，并退回它们在本地预扣的钻石。
  void _dropPendingComboTaps() {
    if (_comboQueue.isEmpty) return;
    final pending = List<_ComboTap>.from(_comboQueue);
    _comboQueue.clear();
    var pendingSpend = 0;
    for (final tap in pending) {
      pendingSpend += tap.price;
      if (!tap.completer.isCompleted) tap.completer.complete(false);
    }
    _pendingSpend = max(0, _pendingSpend - pendingSpend);
    _refundComboTaps(pending);
  }

  Future<void> _drainComboQueue() async {
    if (_comboDraining) return;
    _comboDraining = true;
    try {
      while (_comboQueue.isNotEmpty && !_disposed) {
        // 先让出一轮微任务：同一瞬间连续触发的连点会合并进同一批
        // （对齐原版 1.1.55 用 endOfFrame 合并连击请求的做法）。
        await Future<void>.microtask(() {});
        if (_disposed || _comboQueue.isEmpty) break;
        final batch = List<_ComboTap>.from(_comboQueue);
        _comboQueue.clear();
        final first = batch.first;
        try {
          await sendGift(
            first.gift,
            count: batch.length,
            startEffect: false,
            showBanner: false,
            comboBatch: true,
            comboCountOverride: batch.last.comboCount,
          );
          for (final tap in batch) {
            if (!tap.completer.isCompleted) tap.completer.complete(true);
          }
        } on ApiException catch (e) {
          if (e.code == 'INSUFFICIENT_DIAMONDS') {
            cancelCombo();
            // 服务器判定余额不足：退回这批点击的预扣，并放弃剩余排队的连击
            // （不再重复弹错误提示）。
            _dropPendingComboTaps();
          }
          _refundComboTaps(batch);
          if (!first.completer.isCompleted) first.completer.completeError(e);
          for (final tap in batch.skip(1)) {
            if (!tap.completer.isCompleted) tap.completer.complete(false);
          }
        } catch (e, st) {
          _refundComboTaps(batch);
          if (!first.completer.isCompleted) {
            first.completer.completeError(e, st);
          }
          for (final tap in batch.skip(1)) {
            if (!tap.completer.isCompleted) tap.completer.complete(false);
          }
        }
      }
    } finally {
      _comboDraining = false;
      if (_comboQueue.isNotEmpty && !_disposed) {
        unawaited(_drainComboQueue());
      }
    }
  }

  void cancelCombo() {
    _setCombo(null);
  }

  void _setCombo(GiftComboState? state) {
    _comboTimer?.cancel();
    _comboTimer = null;
    _combo = state;
    if (state != null) {
      final remaining = state.deadline.difference(DateTime.now());
      _comboTimer = Timer(remaining.isNegative ? Duration.zero : remaining, () {
        _combo = null;
        _comboTimer = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<String?> _resolveVideoUrl(GiftItem gift) async {
    if (!gift.hasVideo) return null;
    final cached = _videoUrlCache[gift.key];
    if (cached != null && cached.isNotEmpty) return cached;
    final inFlight = _videoUrlInFlight[gift.key];
    if (inFlight != null) return inFlight;
    final token = session.token;
    if (token == null || token.isEmpty) return null;
    final future = () async {
      try {
        final url = await benefits
            .fetchGiftVideo(
              token: token,
              giftName: gift.name,
              category: gift.directory,
            )
            .timeout(const Duration(seconds: 6));
        if (url.isEmpty) return null;
        _videoUrlCache[gift.key] = url;
        unawaited(_saveVideoUrlCache());
        return url;
      } catch (_) {
        return null;
      } finally {
        _videoUrlInFlight.remove(gift.key);
      }
    }();
    _videoUrlInFlight[gift.key] = future;
    return future;
  }

  /// 提前解析/下载礼物特效视频（选中礼物时调用），点击赠送时可直接起播。
  Future<void> prefetchGiftVideo(GiftItem gift) async {
    if (!gift.hasVideo) return;
    final url = await _resolveVideoUrl(gift);
    if (url == null || kIsWeb) return;
    try {
      await GiftVideoCache.obtain(url);
    } catch (_) {
      // 预下载失败不影响后续正式播放时的重试。
    }
  }

  /// 点击赠送后立刻进入全屏特效，不等待扣钻接口回执；服务器失败时由
  /// 调用方按返回的特效 id 调用 [cancelEffectById] 撤销。
  Future<int?> startOptimisticEffect(GiftItem gift, {int comboCount = 1}) {
    if (!gift.hasVideo) return Future<int?>.value(null);
    final previous = _combo;
    final previousActive = previous != null && !previous.isExpired;
    final newSession = !previousActive || previous.gift.key != gift.key;
    if (newSession) clearEffects();
    return _startEffect(gift, comboCount);
  }

  void cancelEffectById(int id) {
    final beforeQueue = _effectQueue.length;
    _effectQueue.removeWhere((e) => e.id == id);
    final current = _effect;
    if (current != null && current.id == id) {
      dismissEffect(id);
      return;
    }
    if (_effectQueue.length != beforeQueue && !_disposed) notifyListeners();
  }

  Future<int?> _startEffect(GiftItem gift, int comboCount) async {
    // 原版：没有特效视频的礼物（如小心心）不创建全屏特效，
    // 只显示连击横幅与聊天行；视频礼物才进入全屏特效队列。
    if (!gift.hasVideo || !_roomActive) return null;
    final generation = _effectGeneration;
    final url = await _resolveVideoUrl(gift);
    if (url == null ||
        _disposed ||
        !_roomActive ||
        generation != _effectGeneration) {
      return null;
    }
    _effectSeq++;
    final next = GiftEffect(
      id: _effectSeq,
      giftName: gift.name,
      imageAsset: gift.iconKey,
      hasVideo: true,
      videoUrl: url,
      comboCount: comboCount,
      durationSeconds: gift.durationSeconds,
    );
    final queued = _effect != null;
    if (queued) {
      _effectQueue.add(next);
    } else {
      _effect = next;
    }
    unawaited(
      CaptureLogService.instance.log(
        'gift_effect_start',
        queued ? '礼物特效进入队列' : '礼物特效开始播放',
        level: 'info',
        detail: {
          'gift': gift.name,
          'comboCount': comboCount,
          'queued': queued,
          'url': CaptureLogService.safeUrl(url),
        },
      ),
    );
    notifyListeners();
    return next.id;
  }

  void dismissEffect(int id) {
    if (_effect?.id != id) return;
    _effectTimer?.cancel();
    _effectTimer = null;
    unawaited(
      CaptureLogService.instance.log(
        'gift_effect_end',
        '礼物特效播放结束',
        level: 'info',
        detail: {'gift': _effect?.giftName ?? ''},
      ),
    );
    _effect = _effectQueue.isEmpty ? null : _effectQueue.removeAt(0);
    notifyListeners();
  }

  /// 设置直播间是否处于可见/可播放特效状态；离开直播间时停止并清空特效，
  /// 同时丢弃在途送礼请求返回后的特效，避免在其他页面继续播放。
  void setRoomActive(bool active) {
    if (_roomActive == active) return;
    _roomActive = active;
    if (!active) clearEffects();
  }

  /// 离开直播间时停止并清空所有待播放/播放中的礼物特效。
  void clearEffects() {
    _effectGeneration++;
    _effectTimer?.cancel();
    _effectTimer = null;
    final hadEffect = _effect != null || _effectQueue.isNotEmpty;
    _effect = null;
    _effectQueue.clear();
    if (!_disposed && hadEffect) notifyListeners();
  }

  void _showBanner({
    required String requestId,
    required GiftItem gift,
    required int count,
  }) {
    // 连续点击同一礼物（连击）时原地更新计数 x1→x2→x3→x4，
    // 不重新创建横幅、不重复左滑入场（抖音样式）。
    final existingIdx = _banners.indexWhere((b) => b.giftName == gift.name);
    if (existingIdx >= 0) {
      final old = _banners[existingIdx];
      _bannerTimers.remove(old.id)?.cancel();
      final updated = GiftBannerState(
        id: old.id,
        requestId: requestId,
        channel: old.channel,
        giftName: gift.name,
        iconKey: gift.iconKey,
        count: count,
        unitPrice: gift.price ?? 0,
      );
      _banners[existingIdx] = updated;
      _bannerTimers[updated.id] = Timer(const Duration(milliseconds: 2500), () {
        _bannerTimers.remove(updated.id);
        _banners.removeWhere((b) => b.id == updated.id);
        if (!_disposed) notifyListeners();
      });
      notifyListeners();
      return;
    }
    // 同一礼物的连击复用同一通道（原版两条通道，上下错开）。
    final same = _banners.where((b) => b.giftName == gift.name).toList();
    int channel;
    if (same.isNotEmpty) {
      channel = same.first.channel;
      for (final old in same) {
        _bannerTimers.remove(old.id)?.cancel();
        _banners.remove(old);
      }
    } else {
      channel = _banners.any((b) => b.channel == 0) ? 1 : 0;
      final occupied = _banners.where((b) => b.channel == channel).toList();
      for (final old in occupied) {
        _bannerTimers.remove(old.id)?.cancel();
        _banners.remove(old);
      }
    }
    final banner = GiftBannerState(
      id: ++_bannerSeq,
      requestId: requestId,
      channel: channel,
      giftName: gift.name,
      iconKey: gift.iconKey,
      count: count,
      unitPrice: gift.price ?? 0,
    );
    _banners.add(banner);
    _bannerTimers[banner.id] = Timer(const Duration(milliseconds: 2500), () {
      _bannerTimers.remove(banner.id);
      _banners.removeWhere((b) => b.id == banner.id);
      if (!_disposed) notifyListeners();
    });
    notifyListeners();
  }

  /// 清除当前所有连击横幅（用于测试/离开房间清理）。
  void clearBanners() {
    for (final timer in _bannerTimers.values) {
      timer.cancel();
    }
    _bannerTimers.clear();
    _banners.clear();
    if (!_disposed) notifyListeners();
  }

  void _removeOtherBanners(String keepGiftName) {
    final stale = _banners.where((b) => b.giftName != keepGiftName).toList();
    if (stale.isEmpty) return;
    for (final b in stale) {
      _bannerTimers.remove(b.id)?.cancel();
      _banners.remove(b);
    }
  }

  void _removeBannerByRequest(String requestId) {
    final matches = _banners.where((b) => b.requestId == requestId).toList();
    if (matches.isEmpty) return;
    for (final b in matches) {
      _bannerTimers.remove(b.id)?.cancel();
      _banners.remove(b);
    }
    if (!_disposed) notifyListeners();
  }

  /// Clears cached effect resources. Account data and gift history stay intact.
  Future<void> clearEffectCache() async {
    _videoUrlCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(videoUrlsPrefsKey);
    } catch (_) {
      // Ignore preference failures.
    }
    try {
      final temp = await getTemporaryDirectory();
      final dir = Directory(
        '${temp.path}${Platform.pathSeparator}gift_effects',
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Temp directory may be unavailable in tests / restricted environments.
    }
    try {
      await GiftVideoCache.clear();
    } catch (_) {
      // Cache directory may be unavailable in tests.
    }
    notifyListeners();
  }

  // ===== Selected exhibition (甄选展馆) =====

  List<GiftItem> get exhibitionItems =>
      _catalog?.itemsByDirectory['exhibition'] ?? const [];

  int get exhibitionFloorCount =>
      (exhibitionItems.length + exhibitPerFloor - 1) ~/ exhibitPerFloor;

  int exhibitNeed(GiftItem gift) => 1;

  int exhibitHave(GiftItem gift) => _exhibitLit[gift.name] ?? 0;

  bool isExhibitLit(GiftItem gift) => exhibitHave(gift) >= exhibitNeed(gift);

  int get exhibitLitTotal => exhibitionItems.where(isExhibitLit).length;

  List<GiftItem> floorItems(int floorIndex) {
    final start = floorIndex * exhibitPerFloor;
    if (start < 0 || start >= exhibitionItems.length) return const [];
    final end = min(start + exhibitPerFloor, exhibitionItems.length);
    return exhibitionItems.sublist(start, end);
  }

  /// Lowest floor that still has unlit gifts, or null when already 满贯.
  int? get lowestIncompleteFloor {
    for (var i = 0; i < exhibitionFloorCount; i++) {
      if (floorItems(i).any((g) => !isExhibitLit(g))) return i;
    }
    return null;
  }

  int missingCount(GiftItem gift) =>
      max(0, exhibitNeed(gift) - exhibitHave(gift));

  int costFor(Iterable<GiftItem> items) {
    var total = 0;
    for (final gift in items) {
      total += missingCount(gift) * (gift.price ?? 0);
    }
    return total;
  }

  int floorCost(int floorIndex) => costFor(floorItems(floorIndex));

  int get allFloorsCost => costFor(exhibitionItems);

  List<GiftItem> missingItems({int? floorIndex}) {
    final scope = floorIndex == null ? exhibitionItems : floorItems(floorIndex);
    return scope.where((g) => missingCount(g) > 0).toList(growable: false);
  }

  /// Sends the missing count for one gift and marks it lit.
  Future<int> lightExhibitGift(GiftItem gift) async {
    final count = missingCount(gift);
    if (count <= 0) return 0;
    final receipt = await sendGift(gift, count: count);
    _exhibitLit = {..._exhibitLit, gift.name: exhibitHave(gift) + count};
    await _saveExhibit();
    notifyListeners();
    return receipt.amount;
  }

  /// Sends the missing gifts for one floor (or all floors) and marks them lit.
  Future<int> lightExhibit({int? floorIndex}) async {
    var spent = 0;
    for (final gift in missingItems(floorIndex: floorIndex)) {
      spent += await lightExhibitGift(gift);
    }
    return spent;
  }

  @override
  void dispose() {
    _disposed = true;
    _comboTimer?.cancel();
    _effectTimer?.cancel();
    for (final pending in _comboQueue) {
      if (!pending.completer.isCompleted) pending.completer.complete(false);
    }
    _comboQueue.clear();
    for (final timer in _bannerTimers.values) {
      timer.cancel();
    }
    _bannerTimers.clear();
    _effectQueue.clear();
    super.dispose();
  }
}

class _ComboTap {
  const _ComboTap({
    required this.gift,
    required this.comboCount,
    required this.price,
    required this.completer,
  });

  final GiftItem gift;
  final int comboCount;

  /// 点击时本地预扣的钻石数（发送失败或放弃时退回）。
  final int price;
  final Completer<bool> completer;
}
