import { common } from '@kit.AbilityKit';
import { ConnectionService, ConnectionSnapshot, ConnectionState } from '../commons/ConnectionService';

@Entry
@Component
struct Index {
  @State state: ConnectionState = ConnectionState.IDLE;
  @State detail: string = '';
  @State busy: boolean = false;

  aboutToAppear(): void {
    ConnectionService.init(getContext(this) as common.UIAbilityContext);
    ConnectionService.onChange((snapshot: ConnectionSnapshot): void => {
      this.state = snapshot.state;
      this.detail = snapshot.error;
    });
    this.state = ConnectionService.getState();
  }

  private onToggle(): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    const done = (): void => {
      this.busy = false;
    };
    if (this.state === ConnectionState.CONNECTED) {
      ConnectionService.disconnect().then(done).catch(done);
    } else {
      ConnectionService.connect().then(done).catch(done);
    }
  }

  build() {
    Column({ space: 16 }) {
      Text('ClashHM')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
      Text('状态：' + this.state)
        .fontSize(16)
        .opacity(0.8)
      if (this.detail.length > 0) {
        Text(this.detail)
          .fontSize(12)
          .opacity(0.6)
          .textAlign(TextAlign.Center)
      }
      Button(this.state === ConnectionState.CONNECTED ? '断开' : '连接')
        .width(200)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onToggle();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24)
  }
}
