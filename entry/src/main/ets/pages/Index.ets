import { ConnectionService, ConnectionState } from '../commons/ConnectionService';

@Entry
@Component
struct Index {
  @State state: ConnectionState = ConnectionState.IDLE;

  build() {
    Column({ space: 16 }) {
      Text('ClashHM')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
      Text('M0 骨架 / 状态：' + this.state)
        .fontSize(14)
        .opacity(0.7)

      Button('连接')
        .width(200)
        .onClick(() => {
          // TODO(M2): 实际拉起 ClashVpnAbility，见 docs/technical-plan.md 3.5.1
          this.state = ConnectionService.beginConnect();
        })

      Button('断开')
        .width(200)
        .enabled(this.state !== ConnectionState.IDLE)
        .onClick(() => {
          this.state = ConnectionService.disconnect();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24)
  }
}
