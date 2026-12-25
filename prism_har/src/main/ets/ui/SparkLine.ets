/**
 * 迷你柱状图。固定 SERIES_MAX 个槽位，数据不足时左侧留空，
 * 曲线始终从右往左生长，不会因为点数变化导致整条图左右跳动。
 */
import { SERIES_MAX } from '../model/PerfStats';

// 图形区高度（vp）
const SPARK_H: number = 30;

/**
 * 一条曲线：标题 + 点数与峰值 + 柱状图。
 * 数据全部由外部以 @Prop 传入，组件自己不采集，便于复用。
 */
@Component
export struct SparkLine {
  @Prop title: string;
  @Prop values: number[];
  @Prop barColor: string;
  @Prop unit: string;

  /** 固定的槽位下标数组，用来占满整行宽度。 */
  private slots(): number[] {
    const a: number[] = [];
    for (let i = 0; i < SERIES_MAX; i++) {
      a.push(i);
    }
    return a;
  }

  /** 当前最大值，作为柱高的分母。全为 0 时返回 1，避免除零。 */
  private maxOf(): number {
    let m: number = 0;
    for (let i = 0; i < this.values.length; i++) {
      if (this.values[i] > m) {
        m = this.values[i];
      }
    }
    return m > 0 ? m : 1;
  }

  /** 取第 i 个槽位的值。数据与槽位右对齐，点少时左侧空出的位置为 0。 */
  private valAt(i: number): number {
    const idx: number = i - (SERIES_MAX - this.values.length);
    if (idx < 0 || idx >= this.values.length) {
      return 0;
    }
    return this.values[idx];
  }

  /** 槽位高度：按比例映射到 SPARK_H，最小 1，让 0 值也留一根细线。 */
  private heightAt(i: number): number {
    const v: number = this.valAt(i);
    if (v <= 0) {
      return 1;
    }
    const h: number = Math.round(v / this.maxOf() * SPARK_H);
    return h < 1 ? 1 : h;
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        Text(this.title)
          .fontSize(9)
          .fontColor('#666666')
        Blank()
        Text(this.values.length === 0
          ? '无数据'
          : `${this.values.length}/${SERIES_MAX} 点 · 峰值 ${this.maxOf()} ${this.unit}`)
          .fontSize(8)
          .fontColor('#AAAAAA')
      }
      .width('100%')

      Row({ space: 1 }) {
        ForEach(this.slots(), (i: number) => {
          Column()
            .width(4)
            .height(this.heightAt(i))
            .backgroundColor(this.valAt(i) <= 0 ? '#F0F0F0' : this.barColor)
            .borderRadius(1)
        }, (i: number) => `${this.title}_${i}`)
      }
      .width('100%')
      .height(SPARK_H)
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding({ left: 10, right: 10 })
  }
}
