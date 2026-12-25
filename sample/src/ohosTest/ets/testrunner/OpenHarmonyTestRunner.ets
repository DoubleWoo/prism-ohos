/**
 * 测试运行器。系统以 aa test 拉起后，这里负责找到测试承载 Ability 并启动它，
 * 用例的实际执行由 TestAbility 交给 Hypium。
 */
import { abilityDelegatorRegistry, TestRunner } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const TEST_ABILITY: string = 'TestAbility';

function onAbilityCreate(data: UIAbility): void {
}

function onAddMonitor(err: BusinessError): void {
}

export default class OpenHarmonyTestRunner implements TestRunner {
  onPrepare(): void {
  }

  async onRun(): Promise<void> {
    const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
    const args: abilityDelegatorRegistry.AbilityDelegatorArgs = abilityDelegatorRegistry.getArguments();
    const moduleName: string = args.parameters['-m'];

    const monitor: abilityDelegatorRegistry.AbilityMonitor = {
      abilityName: TEST_ABILITY,
      moduleName: moduleName,
      onAbilityCreate: onAbilityCreate
    };
    delegator.addAbilityMonitor(monitor, onAddMonitor);

    const want: Want = {
      bundleName: args.bundleName,
      abilityName: TEST_ABILITY,
      moduleName: moduleName
    };
    delegator.startAbility(want, (err: BusinessError) => {
    });
  }
}