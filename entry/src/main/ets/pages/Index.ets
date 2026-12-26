import { common, bundleManager, Want } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionService, ConnectionSnapshot, ConnectionState } from '../commons/ConnectionService';
import { DiagLog } from '../commons/DiagLog';
import { DiagExport } from '../commons/DiagExport';
import { ProfileStore, ProfileMeta } from '../commons/ProfileStore';
import { ConfigService } from '../commons/ConfigService';
import { ClashApi, ProxyGroup, DelayResult, ConnectionView, RuleView } from '../commons/ClashApi';
import { CoreLogMonitor } from '../commons/CoreLogMonitor';
import { TrafficMonitor, TrafficSample } from '../commons/TrafficMonitor';
import { AppSettings, AppSettingsData, TunStack, AppAccessMode } from '../commons/AppSettings';
import { AppPicker, PickedApp } from '../commons/AppPicker';

const TEST_URL: string = 'http://connectivitycheck.platform.hicloud.com/generate_204';

// 方向 A「仪表」token
const C_BG: string = '#0b0e13';
const C_PANEL: string = '#11161d';
const C_PANEL2: string = '#0e131a';
const C_LINE: string = '#1d2632';
const C_TXT: string = '#e5ede7';
const C_MUT: string = '#7c8b86';
const C_ACC: string = '#5cf2a8';
const C_DIM: string = '#586773';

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
  @State stack: TunStack = 'system';
  @State appMode: AppAccessMode = 'off';
  @State appList: string[] = [];
  @State appLabels: Record<string, string> = {};
  @State activeTab: number = 0;
  @State appVersion: string = '';
  @State autoUpdateHours: number = 0;
  @State rules: RuleView[] = [];
  @State rulesLoaded: boolean = false;
  @State coreLogs: string[] = [];
  @State profiles: ProfileMeta[] = [];
  @State activeProfileId: string = '';
  @State sortBySpeed: boolean = false;
  @State updateMsg: string = '';
  @State updateChecking: boolean = false;
  private logScroller: Scroller = new Scroller();
  private nodeScroller: Scroller = new Scroller();
  private logTimer: number = -1;
  @State mode: string = 'rule';
  @State testing: boolean = false;
  @State testedCount: number = 0;
  @State testTotal: number = 0;
  @State nodeStatus: Record<string, string> = {};
  private connTimer: number = -1;
  private delayCursor: number = 0;

  aboutToAppear(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    DiagLog.init(ctx.filesDir, 'ui');
    DiagLog.info('UI', 'Index aboutToAppear');
    bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      .then((info: bundleManager.BundleInfo): void => {
        this.appVersion = info.versionName;
      })
      .catch((): void => {
      });
    ConnectionService.init(ctx);
    const saved: AppSettingsData = AppSettings.read(ctx.filesDir);
    this.stack = saved.stack;
    this.appMode = saved.appMode;
    this.appList = saved.appList;
    this.appLabels = saved.appLabels;
    this.autoUpdateHours = saved.autoUpdateHours;
    this.reloadProfiles();
    const meta: ProfileMeta | undefined = ProfileStore.readMeta(ctx.filesDir);
    if (meta !== undefined && meta.source.indexOf('http') === 0 && this.subUrl.length === 0) {
      this.subUrl = meta.source;
    }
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
    this.maybeAutoUpdate();
  }

  aboutToDisappear(): void {
    this.stopPanel();
    this.stopLogPoll();
  }

  private ctx(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private fail(prefix: string, err: BusinessError | Error): void {
    const msg: string = (err as BusinessError).message ?? String(err);
    this.hint = prefix + msg;
    DiagLog.error('UI', prefix + msg);
  }

  private versionLabel(): string {
    return this.appVersion.length > 0 ? ('ClashHM ' + this.appVersion) : 'ClashHM';
  }

  private stateLabel(): string {
    if (this.state === ConnectionState.CONNECTED) {
      return '已连接';
    }
    if (this.state === ConnectionState.CONNECTING) {
      return '连接中';
    }
    if (this.state === ConnectionState.FAILED) {
      return '连接失败';
    }
    return '未连接';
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
    AppSettings.write(ctx.filesDir, {
      stack: stack, mtu: cur.mtu, appMode: cur.appMode, appList: cur.appList, appLabels: cur.appLabels,
      autoUpdateHours: cur.autoUpdateHours
    });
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
      this.hint = '已选 ' + picked.length + ' 个应用，点「保存并应用」生效';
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
      stack: cur.stack, mtu: cur.mtu, appMode: mode, appList: list, appLabels: this.appLabels,
      autoUpdateHours: cur.autoUpdateHours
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
        this.reloadProfiles();
        this.hint = `订阅已保存（${meta.bytes} 字节）`;
        if (this.state === ConnectionState.CONNECTED) {
          ConnectionService.requestReload();
          this.refreshProxies();
          this.hint = this.hint + '，已请求重载配置并刷新节点列表';
        }
        this.busy = false;
      })
      .catch((err: BusinessError): void => {
        this.fail('导入失败：', err);
        this.busy = false;
      });
  }

  private onAutoUpdate(hours: number): void {
    const ctx: common.UIAbilityContext = this.ctx();
    const cur: AppSettingsData = AppSettings.read(ctx.filesDir);
    if (cur.autoUpdateHours === hours) {
      return;
    }
    AppSettings.write(ctx.filesDir, {
      stack: cur.stack, mtu: cur.mtu, appMode: cur.appMode, appList: cur.appList, appLabels: cur.appLabels,
      autoUpdateHours: hours
    });
    this.autoUpdateHours = hours;
    this.hint = hours > 0 ? ('自动更新已设为每 ' + hours + ' 小时') : '自动更新已关闭';
  }

  private maybeAutoUpdate(): void {
    const hours: number = this.autoUpdateHours;
    if (hours <= 0 || this.busy) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    const meta: ProfileMeta | undefined = ProfileStore.readMeta(ctx.filesDir);
    if (meta === undefined || meta.source.indexOf('http') !== 0) {
      return;
    }
    if (Date.now() - meta.updatedAt < hours * 3600 * 1000) {
      return;
    }
    DiagLog.info('PROFILE', 'auto update due hours=' + hours);
    this.hint = '自动更新订阅中…';
    ProfileStore.importFromUrl(ctx.filesDir, meta.source).then((nm: ProfileMeta): void => {
      ConfigService.rebuildRuntime(ctx.filesDir);
      this.hint = '已自动更新订阅（' + nm.bytes + ' 字节）';
      if (this.state === ConnectionState.CONNECTED) {
        ConnectionService.requestReload();
      }
    }).catch((err: BusinessError): void => {
      DiagLog.warn('PROFILE', 'auto update failed: ' + (err.message ?? String(err)));
    });
  }

  private static readUriText(uri: string): string {
    const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      const stat: fs.Stat = fs.statSync(file.fd);
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buf);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      return decoder.decodeToString(new Uint8Array(buf));
    } finally {
      fs.closeSync(file);
    }
  }

  private onImportLocal(): void {
    if (this.busy) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    documentPicker.select(options).then((uris: string[]): void => {
      if (uris.length === 0) {
        return;
      }
      let text: string = '';
      try {
        text = Index.readUriText(uris[0]);
      } catch (_e) {
        this.hint = '读取本地文件失败';
        return;
      }
      try {
        const meta: ProfileMeta = ProfileStore.importFromText(ctx.filesDir, text, '本地配置文件', 'file:' + Date.now());
        ConfigService.rebuildRuntime(ctx.filesDir);
        this.reloadProfiles();
        this.hint = '已导入本地配置（' + meta.bytes + ' 字节）';
        if (this.state === ConnectionState.CONNECTED) {
          ConnectionService.requestReload();
          this.refreshProxies();
          this.hint = this.hint + '，已请求重载配置并刷新节点列表';
        }
      } catch (err) {
        this.fail('导入失败：', err as BusinessError);
      }
    }).catch((err: BusinessError): void => {
      this.fail('选择文件失败：', err);
    });
  }

  private refreshProxies(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    if (!ClashApi.configureFromFiles(ctx.filesDir)) {
      this.hint = '未找到控制端口凭据（先连接一次）';
      return;
    }
    ClashApi.getGroups(true)
      .then((groups: ProxyGroup[]): void => {
        this.groups = groups;
        let found: boolean = false;
        for (const g of groups) {
          if (g.name === this.activeGroup) {
            found = true;
          }
        }
        if (!found && groups.length > 0) {
          for (const g of groups) {
            if (g.name !== 'GLOBAL') {
              this.activeGroup = g.name;
              break;
            }
          }
        }
      })
      .catch((err: BusinessError): void => {
        this.fail('读取代理失败：', err);
      });
  }

  private onSelectNode(node: string): void {
    ClashApi.select(this.currentGroupName(), node)
      .then((): void => {
        this.hint = '已切换到 ' + node + '（' + this.currentGroupName() + '）';
        this.refreshProxies();
      })
      .catch((err: BusinessError): void => {
        this.fail('切换失败：', err);
      });
  }

  private setNodeStatus(name: string, status: string): void {
    const next: Record<string, string> = {};
    const keys: string[] = Object.keys(this.nodeStatus);
    for (const k of keys) {
      next[k] = this.nodeStatus[k];
    }
    next[name] = status;
    this.nodeStatus = next;
  }

  private nodeState(name: string): string {
    const v: string | undefined = this.nodeStatus[name];
    return v !== undefined ? v : 'idle';
  }

  private nodeStateText(name: string): string {
    const st: string = this.nodeState(name);
    if (st === 'testing') {
      return '测速中…';
    }
    if (st === 'ok') {
      return '可用';
    }
    if (st === 'timeout') {
      return '超时';
    }
    return '未测速';
  }

  private nodeStateColor(name: string): string {
    const st: string = this.nodeState(name);
    if (st === 'testing') {
      return C_ACC;
    }
    if (st === 'ok') {
      return C_MUT;
    }
    if (st === 'timeout') {
      return '#ff8a6b';
    }
    return C_DIM;
  }

  private onDelay(): void {
    const names: string[] = this.activeNodes();
    if (names.length === 0 || this.testing) {
      return;
    }
    if (this.state !== ConnectionState.CONNECTED) {
      this.hint = '连接后才能测速';
      return;
    }
    const init: Record<string, string> = {};
    for (const n of names) {
      init[n] = 'idle';
    }
    this.nodeStatus = init;
    this.delays = [];
    this.testing = true;
    this.testedCount = 0;
    this.testTotal = names.length;
    this.delayCursor = 0;
    this.hint = '测速中…';
    DiagLog.info('UI', 'delay test start total=' + names.length);
    const workers: number = names.length < 8 ? names.length : 8;
    const tasks: Promise<void>[] = [];
    for (let i: number = 0; i < workers; i++) {
      tasks.push(this.delayWorker(names));
    }
    Promise.all(tasks).then((): void => {
      this.testing = false;
      const okCount: number = this.delays.length;
      this.hint = '测速完成：' + okCount + ' / ' + names.length + ' 可用';
      DiagLog.info('UI', 'delay test done ok=' + okCount + '/' + names.length);
    }).catch((err: BusinessError): void => {
      this.testing = false;
      this.fail('测速失败：', err);
    });
  }

  private async delayWorker(names: string[]): Promise<void> {
    while (this.delayCursor < names.length) {
      const name: string = names[this.delayCursor];
      this.delayCursor = this.delayCursor + 1;
      await this.delayOne(name);
    }
  }

  private async delayOne(name: string): Promise<void> {
    this.setNodeStatus(name, 'testing');
    try {
      const ms: number = await ClashApi.delay(name, TEST_URL, 3000);
      if (ms > 0) {
        const rows: DelayRow[] = this.delays.slice();
        rows.push({ name: name, delay: ms });
        this.delays = rows;
        this.setNodeStatus(name, 'ok');
      } else {
        this.setNodeStatus(name, 'timeout');
      }
    } catch (_e) {
      this.setNodeStatus(name, 'timeout');
    }
    this.testedCount = this.testedCount + 1;
  }

  private onMode(mode: string): void {
    // 走命令通道（mihomo 的 /configs 改模式需要 PATCH，HarmonyOS http 没有 PATCH）
    ConnectionService.requestMode(mode);
    this.mode = mode;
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

  private currentGroupName(): string {
    if (this.mode === 'global') {
      return 'GLOBAL';
    }
    return this.activeGroup;
  }

  private groupNow(): string {
    const gname: string = this.currentGroupName();
    for (const g of this.groups) {
      if (g.name === gname) {
        return g.now;
      }
    }
    return '';
  }

  private isCurrentNode(node: string): boolean {
    const now: string = this.groupNow();
    return now.length > 0 && now === node;
  }

  private visibleGroups(): ProxyGroup[] {
    const out: ProxyGroup[] = [];
    for (const g of this.groups) {
      if (g.name !== 'GLOBAL') {
        out.push(g);
      }
    }
    return out;
  }

  private loadRules(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    if (!ClashApi.configureFromFiles(ctx.filesDir)) {
      this.hint = '未找到控制端口凭据（先连接一次）';
      return;
    }
    ClashApi.getRules().then((list: RuleView[]): void => {
      this.rules = list;
      this.rulesLoaded = true;
      DiagLog.info('UI', 'rules loaded n=' + list.length);
    }).catch((err: BusinessError): void => {
      this.fail('读取规则失败：', err);
    });
  }

  private closeConn(id: string): void {
    ClashApi.closeConnection(id).then((): void => {
      this.hint = '已关闭连接';
      this.refreshConnections();
    }).catch((err: BusinessError): void => {
      this.fail('关闭连接失败：', err);
    });
  }

  private closeAllConns(): void {
    if (this.state !== ConnectionState.CONNECTED) {
      return;
    }
    ClashApi.closeAllConnections().then((): void => {
      this.hint = '已关闭全部连接';
      this.refreshConnections();
    }).catch((err: BusinessError): void => {
      this.fail('关闭全部失败：', err);
    });
  }

  private startLogPoll(): void {
    this.stopLogPoll();
    this.coreLogs = CoreLogMonitor.recent().slice();
    this.logTimer = setInterval((): void => {
      this.coreLogs = CoreLogMonitor.recent().slice();
    }, 1000);
  }

  private stopLogPoll(): void {
    if (this.logTimer >= 0) {
      clearInterval(this.logTimer);
      this.logTimer = -1;
    }
  }

  private checkUpdate(): void {
    if (this.updateChecking) {
      return;
    }
    this.updateChecking = true;
    this.updateMsg = '检查中…';
    const req: http.HttpRequest = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      connectTimeout: 10000,
      readTimeout: 15000,
      header: { 'User-Agent': 'ClashHM', 'Accept': 'application/vnd.github+json' }
    };
    req.request('https://api.github.com/repos/ches2010/ClashHM/releases/latest', options)
      .then((res: http.HttpResponse): void => {
        req.destroy();
        this.updateChecking = false;
        if (res.responseCode !== 200) {
          this.updateMsg = '检查失败：HTTP ' + res.responseCode;
          return;
        }
        const body: string = res.result as string;
        const k: number = body.indexOf('"tag_name"');
        if (k < 0) {
          this.updateMsg = '检查失败：解析响应';
          return;
        }
        const colon: number = body.indexOf(':', k);
        const q1: number = body.indexOf('"', colon + 1);
        const q2: number = body.indexOf('"', q1 + 1);
        const tag: string = body.substring(q1 + 1, q2);
        const latest: string = tag.indexOf('v') === 0 ? tag.substring(1) : tag;
        if (latest === this.appVersion) {
          this.updateMsg = '已是最新版本（' + this.appVersion + '）';
        } else {
          this.updateMsg = '发现新版本 ' + tag + '（当前 ' + this.appVersion + '）';
        }
      })
      .catch((err: BusinessError): void => {
        req.destroy();
        this.updateChecking = false;
        this.updateMsg = '检查失败：' + (err.message ?? String(err));
      });
  }

  private openGitHub(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: 'https://github.com/ches2010/ClashHM',
      entities: ['entity.system.browsable']
    };
    ctx.startAbility(want).then((): void => {
    }).catch((err: BusinessError): void => {
      this.hint = '打开浏览器失败：' + (err.message ?? String(err));
    });
  }

  private reloadProfiles(): void {
    const ctx: common.UIAbilityContext = this.ctx();
    this.profiles = ProfileStore.listProfiles(ctx.filesDir);
    this.activeProfileId = ProfileStore.getActiveId(ctx.filesDir);
  }

  private onSwitchProfile(id: string): void {
    if (this.busy || id === this.activeProfileId) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    const meta: ProfileMeta | undefined = ProfileStore.switchProfile(ctx.filesDir, id);
    if (meta === undefined) {
      this.hint = '切换失败：配置文件不存在';
      return;
    }
    ConfigService.rebuildRuntime(ctx.filesDir);
    this.reloadProfiles();
    if (meta.source.indexOf('http') === 0) {
      this.subUrl = meta.source;
    }
    this.hint = '已切换到：' + meta.name;
    if (this.state === ConnectionState.CONNECTED) {
      ConnectionService.requestReload();
      this.refreshProxies();
    }
  }

  private onDeleteProfile(id: string): void {
    if (this.busy) {
      return;
    }
    const ctx: common.UIAbilityContext = this.ctx();
    ProfileStore.deleteProfile(ctx.filesDir, id);
    ConfigService.rebuildRuntime(ctx.filesDir);
    this.reloadProfiles();
    this.hint = '已删除订阅';
    if (this.state === ConnectionState.CONNECTED) {
      ConnectionService.requestReload();
    }
  }

  private sortedNodes(): string[] {
    const names: string[] = this.activeNodes().slice();
    if (!this.sortBySpeed) {
      return names;
    }
    names.sort((a: string, b: string): number => {
      const da: number = this.delayOf(a);
      const db: number = this.delayOf(b);
      const na: number = da > 0 ? da : 999999;
      const nb: number = db > 0 ? db : 999999;
      return na - nb;
    });
    return names;
  }

  private locateCurrentNode(): void {
    const names: string[] = this.sortedNodes();
    const now: string = this.groupNow();
    let idx: number = -1;
    for (let i: number = 0; i < names.length; i++) {
      if (names[i] === now) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      this.hint = '当前分组没有选中的节点';
      return;
    }
    this.nodeScroller.scrollToIndex(idx + 1, true);
    this.hint = '已定位：' + now;
  }

  private activeNodes(): string[] {
    const gname: string = this.currentGroupName();
    for (const g of this.groups) {
      if (g.name === gname) {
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

  // ---------- 通用小部件 ----------
  @Builder
  pageHead(title: string, right: string) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(C_TXT)
      Blank()
      Text(right)
        .fontSize(10)
        .fontColor(C_DIM)
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 8, bottom: 6 })
  }

  @Builder
  smallHint(text: string) {
    if (text.length > 0) {
      Text(text)
        .fontSize(11)
        .fontColor(C_DIM)
        .lineHeight(16)
        .width('100%')
        .padding({ top: 10 })
    }
  }

  // ---------- 首页 ----------
  @Builder
  homePage() {
    Column() {
      this.pageHead('连接', 'mihomo v1.19.35')
      Scroll() {
        Column() {
          Stack() {
            Progress({ value: 78, total: 100, type: ProgressType.Ring })
              .width(224)
              .height(224)
              .color(C_ACC)
              .backgroundColor(C_LINE)
              .style({ strokeWidth: 4 })
            Column({ space: 4 }) {
              Text(this.stateLabel())
                .fontSize(23)
                .fontWeight(FontWeight.Medium)
                .fontColor(C_TXT)
              Text(this.state === ConnectionState.CONNECTED ? '已建立隧道' : '按下连接开始')
                .fontSize(10)
                .fontColor(C_MUT)
            }
          }
          .width(232)
          .height(232)
          .margin({ top: 10 })

          Row({ space: 24 }) {
            Text('↑ ' + this.upRate)
              .fontSize(12)
              .fontColor(C_TXT)
            Text('↓ ' + this.downRate)
              .fontSize(12)
              .fontColor(C_TXT)
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .margin({ top: 6 })

          Button(this.state === ConnectionState.CONNECTED ? '断开连接' : '连接')
            .width('100%')
            .height(46)
            .margin({ top: 14 })
            .fontSize(15)
            .fontColor(this.state === ConnectionState.CONNECTED ? C_ACC : C_TXT)
            .backgroundColor(this.state === ConnectionState.CONNECTED ? '#16241f' : '#182130')
            .borderRadius(14)
            .border({ width: 1, color: this.state === ConnectionState.CONNECTED ? '#2c5a47' : C_LINE })
            .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
            .onClick((): void => {
              this.onToggle();
            })

          if (this.detail.length > 0) {
            this.smallHint(this.detail)
          }
          this.smallHint('模式 ' + this.mode + ' · 协议栈 ' + this.stack + ' · 分应用 ' + this.appMode)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 订阅 ----------
  @Builder
  subPage() {
    Column() {
      this.pageHead('订阅', 'Clash YAML · https')
      Scroll() {
        Column() {
          Text('订阅地址')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 16, bottom: 8 })
          Row({ space: 8 }) {
            TextInput({ placeholder: 'https://…', text: this.subUrl })
              .layoutWeight(1)
              .height(40)
              .fontSize(12)
              .fontColor(C_TXT)
              .placeholderColor(C_DIM)
              .backgroundColor(C_PANEL2)
              .borderRadius(10)
              .border({ width: 1, color: C_LINE })
              .onChange((value: string): void => {
                this.subUrl = value;
              })
            Button('更新')
              .width(64)
              .height(40)
              .fontSize(12)
              .fontColor(C_TXT)
              .backgroundColor('#182130')
              .borderRadius(10)
              .enabled(!this.busy)
              .onClick((): void => {
                this.onImport();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Button('导入 / 更新订阅')
            .width('100%')
            .height(42)
            .margin({ top: 16 })
            .fontSize(13)
            .fontColor(C_TXT)
            .backgroundColor('#182130')
            .borderRadius(12)
            .enabled(!this.busy)
            .onClick((): void => {
              this.onImport();
            })

          Text('自动更新')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 18, bottom: 8 })
          Row() {
            Button('关闭')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.autoUpdateHours === 0 ? C_ACC : C_MUT)
              .backgroundColor(this.autoUpdateHours === 0 ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .onClick((): void => {
                this.onAutoUpdate(0);
              })
            Button('12 小时')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.autoUpdateHours === 12 ? C_ACC : C_MUT)
              .backgroundColor(this.autoUpdateHours === 12 ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .onClick((): void => {
                this.onAutoUpdate(12);
              })
            Button('24 小时')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.autoUpdateHours === 24 ? C_ACC : C_MUT)
              .backgroundColor(this.autoUpdateHours === 24 ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .onClick((): void => {
                this.onAutoUpdate(24);
              })
            Button('72 小时')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.autoUpdateHours === 72 ? C_ACC : C_MUT)
              .backgroundColor(this.autoUpdateHours === 72 ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .onClick((): void => {
                this.onAutoUpdate(72);
              })
          }
          .width('100%')
          .borderRadius(10)
          .border({ width: 1, color: C_LINE })
          .clip(true)

          Button('从本地文件导入 YAML')
            .width('100%')
            .height(42)
            .margin({ top: 14 })
            .fontSize(13)
            .fontColor(C_TXT)
            .backgroundColor('#182130')
            .borderRadius(12)
            .enabled(!this.busy)
            .onClick((): void => {
              this.onImportLocal();
            })

          Text('订阅列表')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 18, bottom: 6 })
          if (this.profiles.length === 0) {
            Text('还没有已保存的订阅')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
          } else {
            Column() {
              ForEach(this.profiles, (p: ProfileMeta): void => {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(p.name)
                        .fontSize(12)
                        .fontColor(p.id === this.activeProfileId ? C_ACC : C_TXT)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                      if (p.id === this.activeProfileId) {
                        Text('当前')
                          .fontSize(9)
                          .fontColor(C_ACC)
                          .border({ width: 1, color: '#2c5a47' })
                          .borderRadius(6)
                          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                      }
                    }
                    .width('100%')
                    Text(p.bytes + ' B')
                      .fontSize(10)
                      .fontColor(C_DIM)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Button('删除')
                    .height(26)
                    .fontSize(10)
                    .fontColor(C_MUT)
                    .backgroundColor(Color.Transparent)
                    .borderRadius(8)
                    .border({ width: 1, color: C_LINE })
                    .onClick((): void => {
                      this.onDeleteProfile(p.id);
                    })
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .border({ width: { bottom: 1 }, color: C_LINE })
                .onClick((): void => {
                  this.onSwitchProfile(p.id);
                })
              }, (p: ProfileMeta): string => p.id)
            }
            .width('100%')
          }
          this.smallHint('支持 Clash YAML 与 base64 编码的订阅内容；更新后若已连接会自动重载配置（validate → reload，失败回滚 .bak）。')
          this.smallHint(this.hint)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 节点 ----------
  @Builder
  nodePage() {
    Column() {
      this.pageHead('节点', this.groups.length > 0 ? ('分组 ' + this.groups.length + ' 个') : '未连接')
      List({ space: 0, scroller: this.nodeScroller }) {
        ListItem() {
        Column() {
          Text('模式')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 14, bottom: 8 })
          Row() {
            Button('规则')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.mode === 'rule' ? C_ACC : C_MUT)
              .backgroundColor(this.mode === 'rule' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(this.state === ConnectionState.CONNECTED)
              .onClick((): void => {
                this.onMode('rule');
              })
            Button('全局')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.mode === 'global' ? C_ACC : C_MUT)
              .backgroundColor(this.mode === 'global' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(this.state === ConnectionState.CONNECTED)
              .onClick((): void => {
                this.onMode('global');
              })
            Button('直连')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.mode === 'direct' ? C_ACC : C_MUT)
              .backgroundColor(this.mode === 'direct' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(this.state === ConnectionState.CONNECTED)
              .onClick((): void => {
                this.onMode('direct');
              })
          }
          .width('100%')
          .borderRadius(10)
          .border({ width: 1, color: C_LINE })
          .clip(true)

          Row() {
            Text('分组')
              .fontSize(11)
              .fontColor(C_MUT)
            Blank()
            Button(this.testing ? '测速中…' : '测速')
              .height(30)
              .fontSize(11)
              .fontColor(C_ACC)
              .backgroundColor('#16241f')
              .borderRadius(15)
              .border({ width: 1, color: '#2c5a47' })
              .enabled(this.state === ConnectionState.CONNECTED && this.activeNodes().length > 0 && !this.testing)
              .onClick((): void => {
                this.onDelay();
              })
          }
          .width('100%')
          .padding({ top: 18, bottom: 8 })

          Row({ space: 8 }) {
            Button(this.sortBySpeed ? '排序：速度' : '排序：默认')
              .layoutWeight(1)
              .height(32)
              .fontSize(11)
              .fontColor(this.sortBySpeed ? C_ACC : C_MUT)
              .backgroundColor(this.sortBySpeed ? '#16241f' : C_PANEL2)
              .borderRadius(10)
              .border({ width: 1, color: C_LINE })
              .onClick((): void => {
                this.sortBySpeed = !this.sortBySpeed;
              })
            Button('定位当前')
              .layoutWeight(1)
              .height(32)
              .fontSize(11)
              .fontColor(C_TXT)
              .backgroundColor('#182130')
              .borderRadius(10)
              .border({ width: 1, color: C_LINE })
              .onClick((): void => {
                this.locateCurrentNode();
              })
          }
          .width('100%')
          .margin({ bottom: 8 })

          if (this.mode === 'global') {
            Text('全局模式：下方为 GLOBAL 列表，选择即生效')
              .fontSize(11)
              .fontColor(C_MUT)
              .width('100%')
              .padding({ bottom: 6 })
          }
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.visibleGroups(), (g: ProxyGroup): void => {
              Button(g.name)
                .fontSize(11)
                .height(30)
                .margin({ right: 6, bottom: 6 })
                .fontColor(this.activeGroup === g.name ? C_ACC : C_MUT)
                .backgroundColor(this.activeGroup === g.name ? '#16241f' : C_PANEL2)
                .borderRadius(15)
                .border({ width: 1, color: this.activeGroup === g.name ? '#2c5a47' : C_LINE })
                .onClick((): void => {
                  if (this.testing) {
                    return;
                  }
                  this.activeGroup = g.name;
                  this.delays = [];
                  this.nodeStatus = {};
                  this.testTotal = 0;
                  this.testedCount = 0;
                })
            }, (g: ProxyGroup): string => g.name)
          }
          .width('100%')

          if (this.testing || this.testTotal > 0) {
            Column() {
              Row() {
                Text(this.testing ? '测速进度' : '测速结果')
                  .fontSize(11)
                  .fontColor(C_MUT)
                Blank()
                Text(this.testedCount + ' / ' + this.testTotal)
                  .fontSize(11)
                  .fontColor(C_TXT)
              }
              .width('100%')
              .margin({ bottom: 6 })
              Progress({
                value: this.testedCount,
                total: this.testTotal > 0 ? this.testTotal : 1,
                type: ProgressType.Linear
              })
                .width('100%')
                .color(C_ACC)
                .backgroundColor(C_LINE)
            }
            .width('100%')
            .padding({ top: 4, bottom: 8 })
          }

        }
        .width('100%')
        .padding({ left: 22, right: 22 })
        }
        if (this.activeNodes().length > 0) {
          ForEach(this.sortedNodes(), (node: string): void => {
            ListItem() {
              Row() {
                Column({ space: 2 }) {
                  Row({ space: 6 }) {
                    Text(node)
                      .fontSize(13)
                      .fontColor(this.isCurrentNode(node) ? C_ACC : C_TXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (this.isCurrentNode(node)) {
                      Text('当前')
                        .fontSize(9)
                        .fontColor(C_ACC)
                        .border({ width: 1, color: '#2c5a47' })
                        .borderRadius(6)
                        .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                    }
                  }
                  .width('100%')
                  Text(this.nodeStateText(node))
                    .fontSize(10)
                    .fontColor(this.nodeStateColor(node))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.delayOf(node) > 0) {
                  Text(this.delayOf(node).toFixed(0) + ' ms')
                    .fontSize(12)
                    .fontColor(C_ACC)
                }
              }
              .width('100%')
              .height(48)
              .padding({ left: 22, right: 22 })
              .border({ width: { bottom: 1 }, color: C_LINE })
              .onClick((): void => {
                this.onSelectNode(node);
              })
            }
          }, (node: string): string => node)
        } else {
          ListItem() {
            Text('连接后可查看节点并测速')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
              .padding({ left: 22, right: 22, top: 12 })
          }
        }
        ListItem() {
          Column() {
            this.smallHint(this.hint)
          }
          .width('100%')
          .padding({ left: 22, right: 22, bottom: 24 })
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 规则 ----------
  @Builder
  rulesPage() {
    Column() {
      this.pageHead('规则', this.rulesLoaded ? (this.rules.length + ' 条') : '未加载')
      Scroll() {
        Column() {
          Row() {
            Text('按顺序匹配')
              .fontSize(11)
              .fontColor(C_MUT)
            Blank()
            Button('刷新')
              .height(30)
              .fontSize(11)
              .fontColor(C_ACC)
              .backgroundColor('#16241f')
              .borderRadius(15)
              .border({ width: 1, color: '#2c5a47' })
              .onClick((): void => {
                this.loadRules();
              })
          }
          .width('100%')
          .padding({ top: 12, bottom: 6 })

          if (!this.rulesLoaded) {
            Text('连接后点「刷新」加载规则')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
          } else {
            Column() {
              ForEach(this.rules.slice(0, 200), (r: RuleView, index: number): void => {
                Row() {
                  Text((index + 1).toString())
                    .fontSize(10)
                    .fontColor(C_DIM)
                    .width(28)
                  Column({ space: 2 }) {
                    Text(r.type + ' ' + r.payload)
                      .fontSize(11)
                      .fontColor(C_TXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text('→ ' + r.proxy)
                      .fontSize(10)
                      .fontColor(C_MUT)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .border({ width: { bottom: 1 }, color: C_LINE })
              }, (r: RuleView, index: number): string => index.toString() + r.type + r.payload)
            }
            .width('100%')
            if (this.rules.length > 200) {
              this.smallHint('只显示前 200 条，共 ' + this.rules.length + ' 条')
            }
          }
          this.smallHint(this.hint)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 分应用 ----------
  @Builder
  appPage() {
    Column() {
      this.pageHead('分应用', this.appMode === 'off' ? '已关闭' : (this.appList.length + ' 个应用'))
      Scroll() {
        Column() {
          Row() {
            Button('关闭')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.appMode === 'off' ? C_ACC : C_MUT)
              .backgroundColor(this.appMode === 'off' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.applyApps('off', this.appList);
              })
            Button('白名单')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.appMode === 'allow' ? C_ACC : C_MUT)
              .backgroundColor(this.appMode === 'allow' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.applyApps('allow', this.appList);
              })
            Button('黑名单')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.appMode === 'deny' ? C_ACC : C_MUT)
              .backgroundColor(this.appMode === 'deny' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.applyApps('deny', this.appList);
              })
          }
          .width('100%')
          .margin({ top: 14 })
          .borderRadius(10)
          .border({ width: 1, color: C_LINE })
          .clip(true)

          Text('已选应用')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 18, bottom: 6 })

          if (this.appList.length === 0) {
            Text('尚未选择应用')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
          } else {
            Column() {
              ForEach(this.appList, (name: string): void => {
                Row() {
                  Text(this.appLabel(name))
                    .fontSize(12)
                    .fontColor(C_TXT)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Button('移除')
                    .height(28)
                    .fontSize(11)
                    .fontColor(C_MUT)
                    .backgroundColor(Color.Transparent)
                    .borderRadius(8)
                    .border({ width: 1, color: C_LINE })
                    .onClick((): void => {
                      this.removeApp(name);
                    })
                }
                .width('100%')
                .height(44)
                .border({ width: { bottom: 1 }, color: C_LINE })
              }, (name: string): string => name)
            }
            .width('100%')
          }

          Button('＋ 从系统选择器选择应用')
            .width('100%')
            .height(42)
            .margin({ top: 16 })
            .fontSize(13)
            .fontColor(C_TXT)
            .backgroundColor('#182130')
            .borderRadius(12)
            .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
            .onClick((): void => {
              this.onPickApps();
            })

          Button('保存并应用')
            .width('100%')
            .height(42)
            .margin({ top: 10 })
            .fontSize(13)
            .fontColor(C_ACC)
            .backgroundColor('#16241f')
            .borderRadius(12)
            .border({ width: 1, color: '#2c5a47' })
            .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
            .onClick((): void => {
              this.applyApps(this.appMode, this.appList);
            })

          this.smallHint('黑名单：所选应用绕过 VPN；白名单：仅所选应用走 VPN。已连接时保存会自动重连 TUN。')
          this.smallHint(this.hint)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 活动连接 ----------
  @Builder
  connPage() {
    Column() {
      this.pageHead('活动连接', this.state === ConnectionState.CONNECTED ? (this.conns.length + ' 条') : '未连接')
      Scroll() {
        Column() {
          Row({ space: 24 }) {
            Text('↑ ' + this.upRate)
              .fontSize(12)
              .fontColor(C_TXT)
            Text('↓ ' + this.downRate)
              .fontSize(12)
              .fontColor(C_TXT)
          }
          .width('100%')
          .padding({ top: 14 })

          Row() {
            Text('连接')
              .fontSize(11)
              .fontColor(C_MUT)
            Blank()
            Button('全部关闭')
              .height(30)
              .fontSize(11)
              .fontColor(C_ACC)
              .backgroundColor('#16241f')
              .borderRadius(15)
              .border({ width: 1, color: '#2c5a47' })
              .enabled(this.state === ConnectionState.CONNECTED && this.conns.length > 0)
              .onClick((): void => {
                this.closeAllConns();
              })
          }
          .width('100%')
          .padding({ top: 18, bottom: 6 })

          if (this.state !== ConnectionState.CONNECTED) {
            Text('连接后显示活动连接')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
          } else if (this.conns.length === 0) {
            Text('暂无活动连接')
              .fontSize(12)
              .fontColor(C_DIM)
              .width('100%')
          } else {
            Column() {
              ForEach(this.conns, (c: ConnectionView): void => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(c.host.length > 0 ? c.host : '(unknown)')
                      .fontSize(12)
                      .fontColor(C_TXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    Text(c.rule + (c.chain.length > 0 ? ' → ' + c.chain : ''))
                      .fontSize(10)
                      .fontColor(C_DIM)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Button('关闭')
                    .height(28)
                    .fontSize(11)
                    .fontColor(C_MUT)
                    .backgroundColor(Color.Transparent)
                    .borderRadius(8)
                    .border({ width: 1, color: C_LINE })
                    .onClick((): void => {
                      this.closeConn(c.id);
                    })
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .border({ width: { bottom: 1 }, color: C_LINE })
              }, (c: ConnectionView): string => c.id)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  // ---------- 设置 ----------
  @Builder
  setPage() {
    Column() {
      this.pageHead('设置', this.versionLabel())
      Scroll() {
        Column() {
          Text('协议栈')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 14, bottom: 8 })
          Row() {
            Button('system')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.stack === 'system' ? C_ACC : C_MUT)
              .backgroundColor(this.stack === 'system' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.onStack('system');
              })
            Button('gvisor')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.stack === 'gvisor' ? C_ACC : C_MUT)
              .backgroundColor(this.stack === 'gvisor' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.onStack('gvisor');
              })
            Button('mixed')
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.stack === 'mixed' ? C_ACC : C_MUT)
              .backgroundColor(this.stack === 'mixed' ? '#16241f' : C_PANEL2)
              .borderRadius(0)
              .enabled(!this.busy && this.state !== ConnectionState.CONNECTING)
              .onClick((): void => {
                this.onStack('mixed');
              })
          }
          .width('100%')
          .borderRadius(10)
          .border({ width: 1, color: C_LINE })
          .clip(true)
          this.smallHint('已连接时切换会自动断开并重连 TUN。')

          Button('导出诊断日志')
            .width('100%')
            .height(42)
            .margin({ top: 20 })
            .fontSize(13)
            .fontColor(C_TXT)
            .backgroundColor('#182130')
            .borderRadius(12)
            .enabled(!this.busy)
            .onClick((): void => {
              this.onExport();
            })
          this.smallHint(this.exportHint)

          Row() {
            Text('内核')
              .fontSize(13)
              .fontColor(C_TXT)
            Blank()
            Text('mihomo v1.19.35')
              .fontSize(11)
              .fontColor(C_DIM)
          }
          .width('100%')
          .height(48)
          .border({ width: { bottom: 1 }, color: C_LINE })

          Row() {
            Text('版本')
              .fontSize(13)
              .fontColor(C_TXT)
            Blank()
            Text(this.versionLabel())
              .fontSize(11)
              .fontColor(C_DIM)
          }
          .width('100%')
          .height(48)
          .border({ width: { bottom: 1 }, color: C_LINE })

          Row() {
            Text('检查更新')
              .fontSize(13)
              .fontColor(C_TXT)
            Blank()
            Button(this.updateChecking ? '检查中…' : '检查')
              .height(28)
              .fontSize(11)
              .fontColor(C_ACC)
              .backgroundColor('#16241f')
              .borderRadius(14)
              .border({ width: 1, color: '#2c5a47' })
              .enabled(!this.updateChecking)
              .onClick((): void => {
                this.checkUpdate();
              })
          }
          .width('100%')
          .height(48)
          .border({ width: { bottom: 1 }, color: C_LINE })
          this.smallHint(this.updateMsg)

          Text('项目简介')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 18, bottom: 6 })
          Text('ClashHM 是面向 HarmonyOS 的 mihomo（Clash.Meta）客户端：通过系统 VPN 扩展接管流量，内置 mihomo 内核；支持订阅管理、节点与测速、分应用代理、协议栈切换、规则 / 全局 / 直连模式、流量与连接面板。源码以 GPL-3.0 发布。')
            .fontSize(11)
            .lineHeight(17)
            .fontColor(C_MUT)
            .width('100%')

          Button('GitHub 项目页')
            .width('100%')
            .height(42)
            .margin({ top: 12 })
            .fontSize(13)
            .fontColor(C_TXT)
            .backgroundColor('#182130')
            .borderRadius(12)
            .onClick((): void => {
              this.openGitHub();
            })
          this.smallHint('https://github.com/ches2010/ClashHM')

          Text('内核日志')
            .fontSize(11)
            .fontColor(C_MUT)
            .width('100%')
            .padding({ top: 18, bottom: 6 })
          Column() {
            Scroll(this.logScroller) {
              Column({ space: 4 }) {
                if (this.coreLogs.length === 0) {
                  Text('连接后显示内核日志（最近 60 条）')
                    .fontSize(11)
                    .fontColor(C_DIM)
                    .width('100%')
                } else {
                  ForEach(this.coreLogs, (line: string, index: number): void => {
                    Text(line)
                      .fontSize(10)
                      .fontColor(C_MUT)
                      .width('100%')
                  }, (line: string, index: number): string => index.toString() + ':' + line)
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .height(220)
            .scrollBar(BarState.Auto)
            .edgeEffect(EdgeEffect.None)
          }
          .width('100%')
          .padding(10)
          .backgroundColor(C_PANEL2)
          .borderRadius(10)
          .border({ width: 1, color: C_LINE })
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_PANEL)
  }

  @Builder
  tabBar(index: number, label: string) {
    Column({ space: 4 }) {
      Row()
        .width(18)
        .height(2)
        .backgroundColor(this.activeTab === index ? C_ACC : Color.Transparent)
      Text(label)
        .fontSize(10)
        .fontColor(this.activeTab === index ? C_ACC : C_DIM)
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.End, index: this.activeTab }) {
        TabContent() {
          this.homePage()
        }.tabBar(this.tabBar(0, '首页'))

        TabContent() {
          this.subPage()
        }.tabBar(this.tabBar(1, '订阅'))

        TabContent() {
          this.nodePage()
        }.tabBar(this.tabBar(2, '节点'))

        TabContent() {
          this.rulesPage()
        }.tabBar(this.tabBar(3, '规则'))

        TabContent() {
          this.appPage()
        }.tabBar(this.tabBar(4, '分应用'))

        TabContent() {
          this.connPage()
        }.tabBar(this.tabBar(5, '活动'))

        TabContent() {
          this.setPage()
        }.tabBar(this.tabBar(6, '设置'))
      }
      .barHeight(56)
      .barBackgroundColor('#0d1219')
      .divider({ strokeWidth: 1, color: C_LINE })
      .scrollable(false)
      .animationDuration(0)
      .onChange((index: number): void => {
        this.activeTab = index;
        if (index === 3) {
          this.loadRules();
        }
        if (index === 6) {
          this.startLogPoll();
        } else {
          this.stopLogPoll();
        }
      })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_BG)
  }
}
