import 'package:flutter/widgets.dart';

/// 全局页面路由观察者：直播间据此感知是否有整页路由盖在自己上方
/// （如展馆、充值、个人中心、AI 聊天），以便暂停/停止礼物特效。
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();
