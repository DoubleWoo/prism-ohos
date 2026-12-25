import { appTasks } from '@ohos/hvigor-ohos-plugin';
import { prismReleaseGuard } from './hvigor/check-prism-plugin';

export default {
  system: appTasks,
  plugins: [prismReleaseGuard()]
};
