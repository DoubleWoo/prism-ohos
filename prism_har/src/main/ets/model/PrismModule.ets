/**
 * 各功能模块统一的挂载契约。面板按注册顺序遍历模块，只调用这四个方法，
 * 模块自己决定要采什么、怎么停。
 */
export interface PrismModule {
  // 模块标识，用于去重与日志定位
  readonly id: string;
  // 面板上显示的名字
  readonly title: string;
  // 面板打开、该模块被激活时调用，在这里启动采集
  onAttach(): void;
  // 模块切走或面板关闭时调用，必须在这里停采集、释放监听
  onDetach(): void;
  // 响应用户的手动刷新
  refresh(): void;
}
