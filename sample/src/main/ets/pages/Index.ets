/**
 * 示例首页。三个入口分别覆盖页面渲染、崩溃与网络三条链路，
 * 进入时写入 AppStorage 与偏好数据，供 Prism 的数据模块查看。
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';

interface DemoProfile {
  level: number;
  tags: string[];
}

@Entry
@Component
struct Index {
  aboutToAppear(): void {
    AppStorage.setOrCreate<string>('demo_user_name', '棱镜测试用户');
    AppStorage.setOrCreate<number>('demo_login_count', 42);
    AppStorage.setOrCreate<boolean>('demo_is_vip', true);
    AppStorage.setOrCreate<string>('demo_cache_token',
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1aWQiOjEwMDF9.demo-signature');
    const profile: DemoProfile = { level: 3, tags: ['debug', 'demo', 'harmony'] };
    AppStorage.setOrCreate<DemoProfile>('demo_profile', profile);
    this.seedPreferences();
  }

  /** 写两个偏好文件，覆盖中文、整数、布尔、长字符串四种值。 */
  private seedPreferences(): void {
    try {
      const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const settings: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: 'demo_settings' });
      settings.putSync('nickname', '棱镜测试用户');
      settings.putSync('launch_count', 128);
      settings.putSync('is_vip', true);
      settings.putSync('theme_mode', 'dark');
      settings.flushSync();

      const cache: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: 'demo_cache' });
      cache.putSync('last_token', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1aWQiOjEwMDF9.demo-signature');
      cache.putSync('expire_at', 1799999999000);
      cache.flushSync();
      console.info('[Sample] preferences 演示数据已写入');
    } catch (e) {
      console.error(`[Sample] preferences 写入失败：${e}`);
    }
  }

  /** 跳转到指定页面，失败只记日志。 */
  private openPage(url: string): void {
    console.info(`[Sample] 准备跳转 ${url}`);
    router.pushUrl({ url: url }, router.RouterMode.Standard, (err: BusinessError) => {
      if (err) {
        console.error(`[Sample] 跳转失败：${err.code} ${err.message}`);
        return;
      }
      console.info(`[Sample] 跳转成功 ${url}`);
    });
  }

  build() {
    Column({ space: 20 }) {
      Text('Prism Sample')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)

      Text('三个入口，分别对应页面渲染、崩溃与网络三条链路')
        .fontSize(12)
        .fontColor('#888888')
        .textAlign(TextAlign.Center)

      Button('页面测试')
        .width('92%')
        .onClick(() => {
          this.openPage('pages/PageTestPage');
        })

      Button('触发一次崩溃')
        .width('92%')
        .backgroundColor('#E64545')
        .onClick(() => {
          throw new Error('Prism sample crash');
        })

      Button('网络请求测试')
        .width('92%')
        .backgroundColor('#2FA84F')
        .onClick(() => {
          this.openPage('pages/NetworkTestPage');
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(20)
  }
}