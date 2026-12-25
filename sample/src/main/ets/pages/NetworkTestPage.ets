/**
 * 网络请求测试。两个按钮都用原始 ohos.net.http 直连，宿主代码里没有任何 Prism 调用，
 * 用来验证零侵入拦截器能否自动抓到成功与失败两种结果。
 */
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';

/** 一言公开接口，免费、免 Key、返回 JSON。分类限定为文学与哲学，避免随机到不合适的内容。 */
const OK_URL: string = 'https://v1.hitokoto.cn/?c=d&c=k';
const FAIL_URL: string = 'http://127.0.0.1:9/prism-ping';

interface HitokotoResp {
  hitokoto?: string;
  from?: string;
}

@Entry
@Component
struct NetworkTestPage {
  @State private result: string = '尚未发起请求';

  /** 请求一言的公开接口，带上自定义请求头便于在面板里核对。 */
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
      const text: string = typeof resp.result === 'string' ? (resp.result as string) : '';
      let brief: string = `响应 ${text.length} 字符`;
      try {
        const obj: HitokotoResp = JSON.parse(text) as HitokotoResp;
        if (obj.hitokoto) {
          brief = obj.from ? `「${obj.hitokoto}」 —— ${obj.from}` : `「${obj.hitokoto}」`;
        }
      } catch (e) {
        // 响应不是预期 JSON 时退回字符数，不影响本次验证
      }
      this.result = `成功 · HTTP ${resp.responseCode} · ${brief}`;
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