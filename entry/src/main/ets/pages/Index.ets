import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionService, ConnectionSnapshot, ConnectionState } from '../commons/ConnectionService';
import { DiagLog } from '../commons/DiagLog';
import { DiagExport } from '../commons/DiagExport';
import { ProfileStore, ProfileMeta } from '../commons/ProfileStore';
import { ConfigService } from '../commons/ConfigService';
import { ClashApi, ProxyGroup, DelayResult } from '../commons/ClashApi';
import { mediaquery } from '@kit.ArkUI';

const TEST_URL: string = 'http://connectivitycheck.platform.hicloud.com/generate_204';

interface DelayRow {
  name: string;
  delay: number;
}

@Entry
@Component
struct Index {
  @State state: ConnectionState = ConnectionState.IDLE;
  @State detail: string = '';
  @State busy: boolean = false;
  @State exportHint: string = '';
  @State subUrl: string = '';
  @State hint: string = '';
  @State groups: ProxyGroup[] = [];
  @State activeGroup: string = '';
  @State delays: DelayRow[] = [];
  @State isWide: boolean = false;
  private wideListener: mediaquery.MediaQueryListener | null = null;

  aboutToAppear(): void {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    DiagLog.init(ctx.filesDir, 'ui');
    DiagLog.info('UI', 'Index aboutToAppear');
    this.wideListener = mediaquery.matchMediaSync('(min-width: 600vp)');
    this.isWide = this.wideListener.matches;
    this.wideListener.on('change', (result: mediaquery.MediaQueryResult): void => {
      this.isWide = result.matches;
    });
    ConnectionService.init(ctx);
    ConnectionService.onChange((snapshot: ConnectionSnapshot): void => {
      this.state = snapshot.state;
      this.detail = snapshot.error;
      if (snapshot.state === ConnectionState.CONNECTED) {
        ClashApi.configureFromFiles(ctx.filesDir);
        this.refreshProxies();
      }
    });
    this.state = ConnectionService.getState();
  }

  aboutToDisappear(): void {
    if (this.wideListener !== null) {
      this.wideListener.off('change');
    }
  }

  private ctx(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private fail(prefix: string, err: BusinessError | Error): void {
    const msg: string = (err as BusinessError).message ?? String(err);
    this.hint = prefix + msg;
    DiagLog.error('UI', prefix + msg);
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
    const ctx: common.UIAbilityContext = this.ctx();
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

  private onImport(): void {
    const url: string = this.subUrl.trim();
    if (url.length === 0) {
      this.hint = '请填写订阅 URL';
      return;
    }
    if (url.indexOf('http://') === 0) {
      this.hint = '请使用 https 订阅地址';
      return;
    }
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.hint = '正在拉取订阅...';
    const ctx: common.UIAbilityContext = this.ctx();
    ProfileStore.importFromUrl(ctx.filesDir, url)
      .then((meta: ProfileMeta): void => {
        ConfigService.rebuildRuntime(ctx.filesDir);
        this.hint = `订阅已保存（${meta.bytes} 字节）`;
        if (this.state === ConnectionState.CONNECTED) {
          ConnectionService.requestReload();
          this.hint = this.hint + '，已请求重载配置';
        }
        this.busy = false;
      })
      .catch((err: BusinessError): void => {
        this.fail('导入失败：', err);
        this.busy = false;
      });
  }

  private refreshProxies(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    if (!ClashApi.configureFromFiles(ctx.filesDir)) {
      this.hint = '未找到控制端口凭据（先连接一次）';
      return;
    }
    ClashApi.getGroups()
      .then((groups: ProxyGroup[]): void => {
        this.groups = groups;
        let found: boolean = false;
        for (const g of groups) {
          if (g.name === this.activeGroup) {
            found = true;
          }
        }
        if (!found && groups.length > 0) {
          this.activeGroup = groups[0].name;
        }
        this.hint = '分组 ' + groups.length + ' 个';
      })
      .catch((err: BusinessError): void => {
        this.fail('读取代理失败：', err);
      });
  }

  private onSelectNode(node: string): void {
    ClashApi.select(this.activeGroup, node)
      .then((): void => {
        this.hint = '已切换到 ' + node;
        this.refreshProxies();
      })
      .catch((err: BusinessError): void => {
        this.fail('切换失败：', err);
      });
  }

  private onDelay(): void {
    const names: string[] = this.activeNodes();
    if (names.length === 0) {
      return;
    }
    this.hint = '测速中...';
    ClashApi.delayAll(names, TEST_URL, 5000, 8)
      .then((res: DelayResult[]): void => {
        const rows: DelayRow[] = [];
        for (const r of res) {
          rows.push({ name: r.name, delay: r.delay });
        }
        this.delays = rows;
        this.hint = '测速完成：' + rows.length + ' 个节点';
      })
      .catch((err: BusinessError): void => {
        this.fail('测速失败：', err);
      });
  }

  private onMode(mode: string): void {
    // 走命令通道（mihomo 的 /configs 改模式需要 PATCH，HarmonyOS http 没有 PATCH）
    ConnectionService.requestMode(mode);
    this.hint = '已请求切换模式：' + mode;
  }

  private activeNodes(): string[] {
    for (const g of this.groups) {
      if (g.name === this.activeGroup) {
        return g.all;
      }
    }
    return [];
  }

  private delayOf(name: string): number {
    for (const d of this.delays) {
      if (d.name === name) {
        return d.delay;
      }
    }
    return 0;
  }

  private nodeLabel(name: string): string {
    const d: number = this.delayOf(name);
    if (d > 0) {
      return `${name} ${d}ms`;
    }
    if (d < 0) {
      return `${name} ✗`;
    }
    return name;
  }

  @Builder
  headerSection() {
    Text('ClashHM')
      .fontSize(26)
      .fontWeight(FontWeight.Bold)
    Text('状态：' + this.state)
      .fontSize(15)
    if (this.detail.length > 0) {
      Text(this.detail)
        .fontSize(12)
        .opacity(0.6)
    }
    Row({ space: 10 }) {
      Button(this.state === ConnectionState.CONNECTED ? '断开' : '连接')
        .width(140)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onToggle();
        })
      Button('导出日志')
        .width(140)
        .enabled(!this.busy)
        .onClick((): void => {
          this.onExport();
        })
    }

    if (this.exportHint.length > 0) {
      Text(this.exportHint)
        .fontSize(11)
        .opacity(0.6)
    }
  }

  @Builder
  subscriptionSection() {
    Divider()
    Text('订阅')
      .fontSize(16)
    TextInput({ placeholder: '订阅 URL（Clash YAML，https）', text: this.subUrl })
      .width('100%')
      .onChange((value: string): void => {
        this.subUrl = value;
      })
    Button('导入 / 更新订阅')
      .width('100%')
      .enabled(!this.busy)
      .onClick((): void => {
        this.onImport();
      })
  }

  @Builder
  proxySection() {
    Divider()
    Text('代理')
      .fontSize(16)
    Row({ space: 10 }) {
      Button('刷新节点')
        .width(120)
        .enabled(this.state === ConnectionState.CONNECTED)
        .onClick((): void => {
          this.refreshProxies();
        })
      Button('测速')
        .width(100)
        .enabled(this.state === ConnectionState.CONNECTED && this.activeNodes().length > 0)
        .onClick((): void => {
          this.onDelay();
        })
    }
    Row({ space: 10 }) {
      Button('规则')
        .width(80)
        .enabled(this.state === ConnectionState.CONNECTED)
        .onClick((): void => {
          this.onMode('rule');
        })
      Button('全局')
        .width(80)
        .enabled(this.state === ConnectionState.CONNECTED)
        .onClick((): void => {
          this.onMode('global');
        })
      Button('直连')
        .width(80)
        .enabled(this.state === ConnectionState.CONNECTED)
        .onClick((): void => {
          this.onMode('direct');
        })
    }
    if (this.hint.length > 0) {
      Text(this.hint)
        .fontSize(12)
        .opacity(0.7)
    }
  }

  @Builder
  groupsSection() {
    if (this.groups.length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.groups, (g: ProxyGroup): void => {
          Button(g.name)
            .fontSize(12)
            .height(30)
            .margin(4)
            .onClick((): void => {
              this.activeGroup = g.name;
              this.delays = [];
            })
        }, (g: ProxyGroup): string => g.name)
      }
      .width('100%')
    }
    if (this.activeNodes().length > 0) {
      Text('分组：' + this.activeGroup)
        .fontSize(13)
        .opacity(0.8)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.activeNodes(), (node: string): void => {
          Button(this.nodeLabel(node))
            .fontSize(11)
            .height(30)
            .margin(3)
            .onClick((): void => {
              this.onSelectNode(node);
            })
        }, (node: string): string => node)
      }
      .width('100%')
    }
  }

  build() {
    Scroll() {
      if (this.isWide) {
        Row({ space: 16 }) {
          Column({ space: 12 }) {
            this.headerSection()
            this.subscriptionSection()
          }
          .width('46%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            this.proxySection()
            this.groupsSection()
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding(16)
      } else {
        Column({ space: 12 }) {
          this.headerSection()
          this.subscriptionSection()
          this.proxySection()
          this.groupsSection()
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16)
      }
    }
    .width('100%')
    .height('100%')
  }
}
