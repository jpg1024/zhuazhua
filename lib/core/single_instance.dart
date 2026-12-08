import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// 命名互斥体单实例保护：防止双开导致两只宠物并发写同一份配置/成长数据。
/// 互斥体随进程退出由系统自动释放；[release] 供"保存并重启"在拉起新进程前
/// 主动让位（否则新实例会检测到旧实例仍持有互斥体而立即退出）。
class SingleInstance {
  SingleInstance._();

  static const _mutexName = 'zhuazhua_desktop_pet_single_instance';
  static const _synchronize = 0x00100000;

  static final DynamicLibrary? _kernel32 =
      Platform.isWindows ? DynamicLibrary.open('kernel32.dll') : null;

  static final _createMutex = _kernel32!.lookupFunction<
      IntPtr Function(IntPtr, Int32, Pointer<Utf16>),
      int Function(int, int, Pointer<Utf16>)>('CreateMutexW');
  static final _openMutex = _kernel32!.lookupFunction<
      IntPtr Function(Uint32, Int32, Pointer<Utf16>),
      int Function(int, int, Pointer<Utf16>)>('OpenMutexW');
  static final _closeHandle = _kernel32!.lookupFunction<
      Int32 Function(IntPtr),
      int Function(int)>('CloseHandle');

  static int _handle = 0;

  /// 抢占互斥体。返回 false 表示已有实例在运行（调用方应直接退出）。
  static bool acquire() {
    if (!Platform.isWindows) return true;
    if (_handle != 0) return true;
    final name = _mutexName.toNativeUtf16();
    try {
      // 用 OpenMutexW 探测是否已有实例：不依赖 GetLastError——
      // FFI 调用过渡期间 VM 可能覆盖线程错误码，ERROR_ALREADY_EXISTS
      // 判定实测不可靠（双开验证时两个进程都判定为首个实例）。
      final existing = _openMutex(_synchronize, 0, name);
      if (existing != 0) {
        _closeHandle(existing);
        return false;
      }
      _handle = _createMutex(0, 1, name);
      if (_handle == 0) return true; // 创建失败时不阻止启动
      return true;
    } finally {
      calloc.free(name);
    }
  }

  /// 主动释放互斥体（重启交接用，幂等）。
  static void release() {
    if (_handle != 0) {
      _closeHandle(_handle);
      _handle = 0;
    }
  }
}
