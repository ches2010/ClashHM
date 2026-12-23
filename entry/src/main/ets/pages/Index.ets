import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionService, ConnectionSnapshot, ConnectionState } from '../commons/ConnectionService';
import { DiagLog } from '../commons/DiagLog';
import { DiagExport } from '../commons/DiagExport';
import { ProfileStore, ProfileMeta } from '../commons/ProfileStore';
import { ConfigService } from '../commons/ConfigService';
import { ClashApi, ProxyGroup, DelayResult, ConnectionView } from '../commons/ClashApi';
import { TrafficMonitor, TrafficSample } from '../commons/TrafficMonitor';
import { mediaquery } from '@kit.ArkUI';
import { AppSettings, AppSettingsData, TunStack, AppAccessMode } from '../commons/AppSettings';
import { AppPicker, PickedApp } from '../commons/AppPicker';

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
  @State upRate: string = '0 B/s';
  @State downRate: string = '0 B/s';
  @State conns: ConnectionView[] = [];
  private connTimer: number = -1;
  @State isWide: boolean = false;
  @State stack: TunStack = 'system';
  @State appMode: AppAccessMode = 'off';
  @State appList: string[] = [];
  @State appLabels: Record<string, string> = {};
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
    const saved: AppSettingsData = AppSettings.read(ctx.filesDir);
    this.stack = saved.stack;
    this.appMode = saved.appMode;
    this.appList = saved.appList;
    this.appLabels = saved.appLabels;
    ConnectionService.onChange((snapshot: ConnectionSnapshot): void => {
      this.state = snapshot.state;
      this.detail = snapshot.error;
      if (snapshot.state === ConnectionState.CONNECTED) {
        ClashApi.configureFromFiles(ctx.filesDir);
        this.refreshProxies();
        this.startPanel();
      } else {
        this.stopPanel();
      }
    });
    this.state = ConnectionService.getState();
    if (this.state === ConnectionState.CONNECTED) {
      ClashApi.configureFromFiles(ctx.filesDir);
      this.startPanel();
    }
  }

  aboutToDisappear(): void {
    if (this.wideListener !== null) {
      this.wideListener.off('change');
    }
    this.stopPanel();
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

  private onStack(stack: TunStack): void {
    if (this.busy) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    const cur: AppSettingsData = AppSettings.read(ctx.filesDir);
    if (cur.stack === stack) {
      return;
    }
    AppSettings.write(ctx.filesDir, { stack: stack, mtu: cur.mtu, appMode: cur.appMode, appList: cur.appList, appLabels: cur.appLabels });
    this.stack = stack;
    if (this.state === ConnectionState.CONNECTED) {
      this.busy = true;
      this.hint = '协议栈已切换为 ' + stack + '，正在重连 TUN...';
      ConnectionService.disconnect().then((): void => {
        ConnectionService.connect().then((): void => {
          this.busy = false;
        }).catch((): void => {
          this.busy = false;
        });
      }).catch((): void => {
        this.busy = false;
      });
    } else {
      this.hint = '协议栈已设为 ' + stack + '（下次连接生效）';
    }
  }

  private appLabel(name: string): string {
    const label: string | undefined = this.appLabels[name];
    if (label !== undefined && label.length > 0) {
      return label + '（' + name + '）';
    }
    return name;
  }

  private onPickApps(): void {
    if (this.busy) {
      return;
    }
    if (!AppPicker.supported()) {
      this.hint = '当前设备不支持系统应用选择器';
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    AppPicker.select(ctx, 50).then((picked: PickedApp[]): void => {
      if (picked.length === 0) {
        return;
      }
      const list: string[] = this.appList.slice();
      const labels: Record<string, string> = {};
      for (const k of this.appList) {
        const old: string | undefined = this.appLabels[k];
        if (old !== undefined) {
          labels[k] = old;
        }
      }
      for (const p of picked) {
        if (p.bundleName.length === 0) {
          continue;
        }
        if (list.indexOf(p.bundleName) < 0) {
          list.push(p.bundleName);
        }
        labels[p.bundleName] = p.label.length > 0 ? p.label : p.bundleName;
      }
      this.appList = list;
      this.appLabels = labels;
      this.hint = '已选 ' + picked.length + ' 个应用，点「保存分应用设置」生效';
    }).catch((err: BusinessError): void => {
      this.hint = '选择应用失败：' + AppPicker.describe(err);
      DiagLog.warn('UI', 'app picker failed: ' + AppPicker.describe(err));
    });
  }

  private removeApp(name: string): void {
    const list: string[] = [];
    const labels: Record<string, string> = {};
    for (const k of this.appList) {
      if (k !== name) {
        list.push(k);
        const v: string | undefined = this.appLabels[k];
        if (v !== undefined) {
          labels[k] = v;
        }
      }
    }
    this.appList = list;
    this.appLabels = labels;
  }

  private applyApps(mode: AppAccessMode, list: string[]): void {
    if (this.busy) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    const cur: AppSettingsData = AppSettings.read(ctx.filesDir);
    if ((mode === 'allow' || mode === 'deny') && list.length === 0) {
      this.hint = (mode === 'allow' ? '白名单' : '黑名单') + '至少选择一个应用';
      return;
    }
    const changed: boolean = cur.appMode !== mode || cur.appList.join(',') !== list.join(',');
    if (!changed) {
      this.hint = '分应用设置未变化';
      return;
    }
    AppSettings.write(ctx.filesDir, {
      stack: cur.stack, mtu: cur.mtu, appMode: mode, appList: list, appLabels: this.appLabels
    });
    this.appMode = mode;
    if (this.state === ConnectionState.CONNECTED) {
      this.busy = true;
      this.hint = '分应用设置已保存，正在重连...';
      ConnectionService.disconnect().then((): void => {
        ConnectionService.connect().then((): void => {
          this.busy = false;
        }).catch((): void => {
          this.busy = false;
        });
      }).catch((): void => {
        this.busy = false;
      });
    } else {
      this.hint = '分应用设置已保存（下次连接生效）';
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

  private static humanRate(n: number): string {
    if (n < 1024) {
      return n + ' B/s';
    }
    if (n < 1024 * 1024) {
      return (n / 1024).toFixed(1) + ' KB/s';
    }
    return (n / 1024 / 1024).toFixed(2) + ' MB/s';
  }

  private startPanel(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    TrafficMonitor.start(ctx.filesDir, (s: TrafficSample): void => {
      this.upRate = Index.humanRate(s.up);
      this.downRate = Index.humanRate(s.down);
    });
    if (this.connTimer >= 0) {
      clearInterval(this.connTimer);
    }
    this.connTimer = setInterval((): void => {
      this.refreshConnections();
    }, 3000);
    this.refreshConnections();
  }

  private stopPanel(): void {
    TrafficMonitor.stop();
    if (this.connTimer >= 0) {
      clearInterval(this.connTimer);
      this.connTimer = -1;
    }
    this.conns = [];
    this.upRate = '0 B/s';
    this.downRate = '0 B/s';
  }

  private refreshConnections(): void {
    ClashApi.configureFromFiles(this.ctx().filesDir);
    ClashApi.getConnections()
      .then((list: ConnectionView[]): void => {
        if (list.length > 12) {
          this.conns = list.slice(0, 12);
        } else {
          this.conns = list;
        }
      })
      .catch((err: BusinessError): void => {
        DiagLog.warn('UI', 'getConnections failed: ' + (err.message ?? String(err)));
      });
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
  stackSection() {
    Divider()
    Text('协议栈')
      .fontSize(16)
    Row({ space: 10 }) {
      Button('system' + (this.stack === 'system' ? ' ✓' : ''))
        .width(108)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onStack('system');
        })
      Button('gvisor' + (this.stack === 'gvisor' ? ' ✓' : ''))
        .width(108)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onStack('gvisor');
        })
      Button('mixed' + (this.stack === 'mixed' ? ' ✓' : ''))
        .width(108)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.onStack('mixed');
        })
    }
    Text('已连接时切换会自动断开并重连 TUN；未连接时下次连接生效')
      .fontSize(11)
      .opacity(0.6)
  }

  @Builder
  appsSection() {
    Divider()
    Text('分应用代理')
      .fontSize(16)
    Row({ space: 10 }) {
      Button('关闭' + (this.appMode === 'off' ? ' ✓' : ''))
        .width(100)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.applyApps('off', this.appList);
        })
      Button('白名单' + (this.appMode === 'allow' ? ' ✓' : ''))
        .width(100)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.applyApps('allow', this.appList);
        })
      Button('黑名单' + (this.appMode === 'deny' ? ' ✓' : ''))
        .width(100)
        .fontSize(13)
        .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
        .onClick((): void => {
          this.applyApps('deny', this.appList);
        })
    }
    Button('从系统选择器选择应用')
      .width('100%')
      .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
      .onClick((): void => {
        this.onPickApps();
      })
    if (this.appList.length === 0) {
      Text('尚未选择应用')
        .fontSize(12)
        .opacity(0.6)
    } else {
      ForEach(this.appList, (name: string): void => {
        Row({ space: 8 }) {
          Text(this.appLabel(name))
            .fontSize(12)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('移除')
            .fontSize(11)
            .height(28)
            .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
            .onClick((): void => {
              this.removeApp(name);
            })
        }
        .width('100%')
      }, (name: string): string => name)
    }
    Button('保存分应用设置')
      .width('100%')
      .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
      .onClick((): void => {
        this.applyApps(this.appMode, this.appList);
      })
    Text('白名单：仅所选应用走 VPN；黑名单：所选应用绕过 VPN。保存后若已连接会自动重连。')
      .fontSize(11)
      .opacity(0.6)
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

  @Builder
  panelSection() {
    Divider()
    Text('流量 / 连接')
      .fontSize(16)
    Text('↑ ' + this.upRate + '    ↓ ' + this.downRate)
      .fontSize(13)
    if (this.state !== ConnectionState.CONNECTED) {
      Text('未连接')
        .fontSize(12)
        .opacity(0.6)
    } else if (this.conns.length === 0) {
      Text('暂无活动连接')
        .fontSize(12)
        .opacity(0.6)
    } else {
      ForEach(this.conns, (c: ConnectionView): void => {
        Column({ space: 2 }) {
          Text(c.host.length > 0 ? c.host : '(unknown)')
            .fontSize(12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
          Text(c.rule + (c.chain.length > 0 ? ' · ' + c.chain : ''))
            .fontSize(10)
            .opacity(0.6)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (c: ConnectionView): string => c.id)
    }
  }

  build() {
    Scroll() {
      if (this.isWide) {
        Row({ space: 16 }) {
          Column({ space: 12 }) {
            this.headerSection()
            this.stackSection()
            this.appsSection()
            this.subscriptionSection()
          }
          .width('46%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            this.proxySection()
            this.groupsSection()
            this.panelSection()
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
          this.stackSection()
          this.appsSection()
          this.subscriptionSection()
          this.proxySection()
          this.groupsSection()
          this.panelSection()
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
