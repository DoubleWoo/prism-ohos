/**
 * 网络请求测试。两个按钮都用原始 ohos.net.http 直连，宿主代码里没有任何 Prism 调用，
 * 用来验证零侵入拦截器能否自动抓到成功与失败两种结果。
 */
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';

const OK_URL: string = 'https://www.example.com/';
const FAIL_URL: string = 'http://127.0.0.1:9/prism-ping';

@Entry
@Component
struct NetworkTestPage {
  @State private result: string = '尚未发起请求';

  /** 请求一个真实存在的公网地址，带上自定义请求头便于在面板里核对。 */
  private requestOk(): void {
    this.result = '请求中…';
    const req: http.HttpRequest = http.createHttp();
    req.request(OK_URL, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 8000,
      readTimeout: 8000,
      header: {
        'X-Prism-Demo': 'hello-prism',
        'Accept-Language': 'zh-CN'
      }
    }).then((resp: http.HttpResponse) => {
      const len: number = typeof resp.result === 'string' ? (resp.result as string).length : 0;
      this.result = `成功 · HTTP ${resp.responseCode} · 响应 ${len} 字符`;
      console.info(`[Sample] 请求成功：${resp.responseCode}`);
      req.destroy();
    }).catch((e: BusinessError) => {
      this.result = `失败 · ${e.code} ${e.message}`;
      console.error(`[Sample] 请求失败：${e.code} ${e.message}`);
      req.destroy();
    });
  }

  /** 连本机 9 端口，连接必然被拒，用于验证失败记录同样被捕获。 */
  private requestFail(): void {
    this.result = '请求中…';
    const req: http.HttpRequest = http.createHttp();
    req.request(FAIL_URL, {
      method: http.RequestMethod.POST,
      extraData: '{"ping":true}',
      connectTimeout: 3000,
      readTimeout: 3000
    }).then((resp: http.HttpResponse) => {
      this.result = `意外成功 · HTTP ${resp.responseCode}`;
      req.destroy();
    }).catch((e: BusinessError) => {
      this.result = `按预期失败 · ${e.code} ${e.message}`;
      console.info(`[Sample] 失败请求按预期失败：${e.code} ${e.message}`);
      req.destroy();
    });
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text('网络请求测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Blank()
        Button('返回')
          .type(ButtonType.Normal)
          .fontSize(12)
          .height(30)
          .backgroundColor('#EEEEEE')
          .fontColor('#333333')
          .onClick(() => {
            router.back();
          })
      }
      .width('100%')

      Text('两次请求都由 ohos.net.http 直连发出，宿主不调用任何 Prism 接口')
        .fontSize(12)
        .fontColor('#888888')

      Button('发起一次成功的请求')
        .width('92%')
        .backgroundColor('#2FA84F')
        .onClick(() => {
          this.requestOk();
        })

      Button('发起一次失败的请求')
        .width('92%')
        .backgroundColor('#E89B2C')
        .onClick(() => {
          this.requestFail();
        })

      Text(this.result)
        .fontSize(13)
        .fontColor('#333333')
        .width('92%')
        .padding(12)
        .backgroundColor('#F5F5F5')
        .borderRadius(6)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .justifyContent(FlexAlign.Start)
    .alignItems(HorizontalAlign.Center)
  }
}