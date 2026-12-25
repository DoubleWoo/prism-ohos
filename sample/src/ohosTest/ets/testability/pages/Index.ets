/**
 * 测试用例运行时的承载页面。测试期间这个页面不可见，
 * 保留它是为了让 TestAbility 有内容可加载。
 */
@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('Prism Test')
        .fontSize(20)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}