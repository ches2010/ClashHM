import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionService, ConnectionSnapshot, ConnectionState } from '../commons/ConnectionService';
import { DiagLog } from '../commons/DiagLog';
import { DiagExport } from '../commons/DiagExport';

@Entry
@Component
struct Index {
  @State state: ConnectionState = ConnectionState.IDLE;
  @State detail: string = '';
  @State busy: boolean = false;
  @State exportHint: string = '';

  aboutToAppear(): void {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    DiagLog.init(ctx.filesDir, 'ui');
    DiagLog.info('UI', 'Index aboutToAppear');
    ConnectionService.init(ctx);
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

  private onExport(): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    DiagExport.save(ctx)
      .then((uri: string): void => {
        this.exportHint = uri.length > 0 ? ('日志已导出：' + uri) : '已取消导出';
        this.busy = false;
      })
      .catch((err: BusinessError): void => {
        this.exportHint = '导出失败：' + (err.message ?? String(err));
        this.busy = false;
      });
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
        .width(220)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onToggle();
        })
      Button('导出日志')
        .width(220)
        .enabled(!this.busy)
        .onClick((): void => {
          this.onExport();
        })
      if (this.exportHint.length > 0) {
        Text(this.exportHint)
          .fontSize(11)
          .opacity(0.6)
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24)
  }
}
