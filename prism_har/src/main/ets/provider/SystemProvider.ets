/**
 * 系统信息采集：设备、应用、权限三段。
 * 每个字段独立兜底，某个字段取不到就显示破折号，不影响同一段里的其他字段。
 */
import { deviceInfo } from '@kit.BasicServicesKit';
import { bundleManager, common } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { SysRow, PermRow, SystemSnapshot } from '../model/SystemInfo';
import { Logger } from '../utils/Logger';

/** 用户可见的敏感权限关键字，命中任意一段即视为敏感权限。 */
const SENSITIVE_KEYS: string[] = ['LOCATION', 'CAMERA', 'MICROPHONE', 'CONTACTS', 'CALENDAR', 'MEDICAL',
  'HEALTH', 'MEDIA', 'READ_WRITE_USER_FILE', 'READ_WRITE_DOWNLOAD', 'DISTRIBUTED_DATASYNC',
  'PASTEBOARD', 'NAVIGATION', 'BACKGROUND_LOCATION', 'READ_MEDIA'];

export class SystemProvider {
  /** 一次性采集三段信息，组装成面板要用的快照。 */
  static collect(ctx: common.UIAbilityContext | null): SystemSnapshot {
    const device: SysRow[] = SystemProvider.collectDevice();
    const app: SysRow[] = [];
    let perms: PermRow[] = [];
    try {
      const info = SystemProvider.bundle();
      if (info !== null) {
        perms = SystemProvider.collectPerms(info);
        SystemProvider.fillApp(app, info, ctx);
      }
    } catch (e) {
      Logger.error('读取 BundleInfo 失败', e);
      app.push({ label: '错误', value: JSON.stringify(e), level: 1 });
    }
    const snap: SystemSnapshot = { device: device, app: app, perms: perms };
    return snap;
  }

  /** 取自身 BundleInfo，同时申请带上权限授予状态。失败返回 null。 */
  private static bundle(): bundleManager.BundleInfo | null {
    try {
      const flags: number = bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION |
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_REQUESTED_PERMISSION;
      return bundleManager.getBundleInfoForSelfSync(flags);
    } catch (e) {
      Logger.error('getBundleInfoForSelfSync 失败', e);
      return null;
    }
  }

  /** 设备信息行。分辨率取不到时只退这一行，其余照常。 */
  private static collectDevice(): SysRow[] {
    const rows: SysRow[] = [];
    rows.push({ label: '厂商', value: SystemProvider.safe(() => deviceInfo.brand), level: 0 });
    rows.push({ label: '机型', value: SystemProvider.safe(() => deviceInfo.productModel), level: 0 });
    rows.push({ label: '系统', value: SystemProvider.safe(() => deviceInfo.osFullName), level: 0 });
    rows.push({ label: 'API 版本', value: SystemProvider.safe(() => `${deviceInfo.sdkApiVersion}`), level: 0 });
    rows.push({ label: '显示版本', value: SystemProvider.safe(() => deviceInfo.displayVersion), level: 0 });
    rows.push({ label: '设备类型', value: SystemProvider.safe(() => deviceInfo.deviceType), level: 0 });
    rows.push({ label: '构建类型', value: SystemProvider.safe(() => deviceInfo.buildType), level: 0 });

    try {
      const d: display.Display = display.getDefaultDisplaySync();
      rows.push({ label: '分辨率', value: `${d.width}×${d.height}`, level: 0 });
      rows.push({ label: '像素密度', value: `${d.densityPixels}`, level: 0 });
    } catch (e) {
      rows.push({ label: '分辨率', value: '不可用', level: 0 });
    }
    return rows;
  }

  private static fillApp(app: SysRow[], info: bundleManager.BundleInfo,
    ctx: common.UIAbilityContext | null): void {
    app.push({ label: '包名', value: info.name, level: 0 });
    app.push({ label: '版本名', value: info.versionName, level: 0 });
    app.push({ label: '版本号', value: `${info.versionCode}`, level: 0 });
    app.push({ label: '应用名', value: SystemProvider.resolveLabel(info.appInfo.label, ctx), level: 0 });

    const isDebug: boolean = info.appInfo.debug;
    const row: SysRow = {
      label: 'debug 标记',
      value: isDebug ? 'true（调试构建）' : 'false（发布构建）',
      level: 0
    };
    app.push(row);
  }

  private static collectPerms(info: bundleManager.BundleInfo): PermRow[] {
    const out: PermRow[] = [];
    const details = info.reqPermissionDetails;
    const states = info.permissionGrantStates;
    if (details === undefined || details === null) {
      return out;
    }
    for (let i = 0; i < details.length; i++) {
      const name: string = details[i].name;
      const granted: boolean = i < states.length && states[i] === bundleManager.PermissionGrantState.PERMISSION_GRANTED;
      const row: PermRow = {
        name: name,
        granted: granted,
        sensitive: SystemProvider.isSensitive(name)
      };
      out.push(row);
    }
    return out;
  }

  /**
     * 应用名可能是 "$string:xxx" 形式的资源引用，需要查资源表才能拿到真实文本。
     * 查不到就原样返回，不影响展示。
     */
  private static resolveLabel(label: string, ctx: common.UIAbilityContext | null): string {
    const prefix: string = '$string:';
    if (label === undefined || label === null || !label.startsWith(prefix)) {
      return label;
    }
    if (ctx === null) {
      return label;
    }
    try {
      const key: string = label.substring(prefix.length);
      return ctx.resourceManager.getStringByNameSync(key);
    } catch (e) {
      return label;
    }
  }

  /** 按关键字判断权限是否敏感。 */
  private static isSensitive(name: string): boolean {
    const upper: string = name.toUpperCase();
    for (let i = 0; i < SENSITIVE_KEYS.length; i++) {
      if (upper.indexOf(SENSITIVE_KEYS[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  /** 取字段的统一包装：空值和异常都变成破折号。 */
  private static safe(fn: () => string): string {
    try {
      const v: string = fn();
      return (v === undefined || v === null || v === '') ? '—' : v;
    } catch (e) {
      return '—';
    }
  }
}
