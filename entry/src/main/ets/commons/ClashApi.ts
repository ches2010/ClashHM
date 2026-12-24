import { http } from '@kit.NetworkKit';
import { SessionStore, VpnCommand } from './SessionStore';
import { DiagLog } from './DiagLog';

export interface ProxyGroup {
  name: string;
  type: string;
  now: string;
  all: string[];
}

export interface DelayResult {
  name: string;
  delay: number;
}

interface RawProxy {
  name?: string;
  type?: string;
  now?: string;
  all?: string[];
}

interface ProxiesResponse {
  proxies: Record<string, RawProxy>;
}

interface DelayResponse {
  delay?: number;
}

interface VersionResponse {
  version?: string;
}

interface RawConnectionMeta {
  host?: string;
  destinationIP?: string;
  destinationPort?: string;
  network?: string;
  type?: string;
}

interface RawConnection {
  id?: string;
  metadata?: RawConnectionMeta;
  upload?: number;
  download?: number;
  chains?: string[];
  rule?: string;
}

interface ConnectionsResponse {
  downloadTotal?: number;
  uploadTotal?: number;
  connections?: RawConnection[];
}

interface RawRule {
  type?: string;
  payload?: string;
  proxy?: string;
}

interface RulesResponse {
  rules?: RawRule[];
}

export interface RuleView {
  type: string;
  payload: string;
  proxy: string;
}

export interface ConnectionView {
  id: string;
  host: string;
  rule: string;
  chain: string;
  upload: number;
  download: number;
}

/**
 * mihomo 控制器客户端（127.0.0.1:9090，Bearer secret）。
 * 注意：分组名可能含 "/" 等字符，所有路径拼接都用 encodeURIComponent。
 */
export class ClashApi {
  private static base: string = 'http://127.0.0.1:9090';
  private static secret: string = '';

  static configure(port: number, secret: string): void {
    ClashApi.base = 'http://127.0.0.1:' + port;
    ClashApi.secret = secret;
  }

  /** 诊断用：让内核解析一个域名，返回控制器 JSON（DNS 未启用时报 "DNS section is disabled"） */
  static async dnsQuery(name: string): Promise<string> {
    const path: string = '/dns/query?name=' + encodeURIComponent(name) + '&type=A';
    return await ClashApi.request(http.RequestMethod.GET, path);
  }

  static configureFromFiles(filesDir: string): boolean {
    const cmd: VpnCommand | undefined = SessionStore.readCommand(filesDir);
    if (cmd === undefined || cmd.secret.length === 0) {
      return false;
    }
    ClashApi.configure(cmd.controllerPort, cmd.secret);
    return true;
  }

  private static async request(method: http.RequestMethod, path: string, body?: string): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        connectTimeout: 5000,
        readTimeout: 8000,
        header: {
          'Authorization': 'Bearer ' + ClashApi.secret,
          'Content-Type': 'application/json'
        }
      };
      if (body !== undefined) {
        options.extraData = body;
      }
      const res: http.HttpResponse = await req.request(ClashApi.base + path, options);
      const text: string = res.result as string;
      if (res.responseCode < 200 || res.responseCode >= 300) {
        throw new Error('HTTP ' + res.responseCode + ' ' + text);
      }
      return text;
    } finally {
      req.destroy();
    }
  }

  static async version(): Promise<string> {
    const txt: string = await ClashApi.request(http.RequestMethod.GET, '/version');
    const parsed: VersionResponse = JSON.parse(txt) as VersionResponse;
    return parsed.version ?? 'unknown';
  }

  /** 取代理分组（默认跳过 GLOBAL；includeGlobal=true 时包含，用于全局模式选节点） */
  static async getGroups(includeGlobal: boolean = false): Promise<ProxyGroup[]> {
    const txt: string = await ClashApi.request(http.RequestMethod.GET, '/proxies');
    const parsed: ProxiesResponse = JSON.parse(txt) as ProxiesResponse;
    const map: Record<string, RawProxy> = parsed.proxies;
    const out: ProxyGroup[] = [];
    const names: string[] = Object.keys(map);
    for (const n of names) {
      const p: RawProxy = map[n];
      const all: string[] = p.all ?? [];
      if (all.length === 0 || (!includeGlobal && n === 'GLOBAL')) {
        continue;
      }
      out.push({ name: n, type: p.type ?? '', now: p.now ?? '', all: all });
    }
    return out;
  }

  /** 切换分组内节点 */
  static async select(group: string, name: string): Promise<void> {
    await ClashApi.request(http.RequestMethod.PUT, '/proxies/' + encodeURIComponent(group), JSON.stringify({ name: name }));
    DiagLog.info('API', `select ${group} -> ${name}`);
  }

  /** 切换代理模式（mihomo /configs 同时支持 PATCH 与 PUT，这里用 PUT） */
  static async setMode(mode: string): Promise<void> {
    await ClashApi.request(http.RequestMethod.PUT, '/configs', JSON.stringify({ mode: mode }));
    DiagLog.info('API', 'mode -> ' + mode);
  }

  /** 单节点延迟测试（毫秒）；失败抛错 */
  static async delay(name: string, url: string, timeoutMs: number): Promise<number> {
    const path: string = '/proxies/' + encodeURIComponent(name) + '/delay?timeout=' + timeoutMs +
      '&url=' + encodeURIComponent(url);
    const txt: string = await ClashApi.request(http.RequestMethod.GET, path);
    const parsed: DelayResponse = JSON.parse(txt) as DelayResponse;
    return parsed.delay ?? -1;
  }

  /** 活动连接列表（GET /connections） */
  static async getConnections(): Promise<ConnectionView[]> {
    const txt: string = await ClashApi.request(http.RequestMethod.GET, '/connections');
    const parsed: ConnectionsResponse = JSON.parse(txt) as ConnectionsResponse;
    const out: ConnectionView[] = [];
    const list: RawConnection[] = parsed.connections ?? [];
    let index: number = 0;
    for (const item of list) {
      const meta: RawConnectionMeta | undefined = item.metadata;
      let host: string = '';
      if (meta !== undefined) {
        host = meta.host ?? (meta.destinationIP ?? '');
      }
      const chains: string[] = item.chains ?? [];
      const chain: string = chains.join(' < ');
      const id: string = item.id ?? ('c' + index);
      index = index + 1;
      out.push({
        id: id,
        host: host,
        rule: item.rule ?? '',
        chain: chain,
        upload: item.upload ?? 0,
        download: item.download ?? 0
      });
    }
    return out;
  }

  /** 有限并发批量测速；失败/超时记为 -1 */
  static async delayAll(names: string[], url: string, timeoutMs: number, concurrency: number): Promise<DelayResult[]> {
    const results: DelayResult[] = [];
    const workers: number = Math.max(1, Math.min(concurrency, names.length));
    let idx: number = 0;
    const runOne = async (): Promise<void> => {
      while (idx < names.length) {
        const cur: string = names[idx];
        idx = idx + 1;
        try {
          const d: number = await ClashApi.delay(cur, url, timeoutMs);
          results.push({ name: cur, delay: d });
        } catch (_e) {
          results.push({ name: cur, delay: -1 });
        }
      }
    };
    const tasks: Promise<void>[] = [];
    for (let i: number = 0; i < workers; i++) {
      tasks.push(runOne());
    }
    await Promise.all(tasks);
    return results;
  }

  /** 规则列表（GET /rules） */
  static async getRules(): Promise<RuleView[]> {
    const txt: string = await ClashApi.request(http.RequestMethod.GET, '/rules');
    const parsed: RulesResponse = JSON.parse(txt) as RulesResponse;
    const out: RuleView[] = [];
    const list: RawRule[] = parsed.rules ?? [];
    for (const r of list) {
      out.push({ type: r.type ?? '', payload: r.payload ?? '', proxy: r.proxy ?? '' });
    }
    return out;
  }

  /** 关闭单个连接（DELETE /connections/{id}） */
  static async closeConnection(id: string): Promise<void> {
    await ClashApi.request(http.RequestMethod.DELETE, '/connections/' + encodeURIComponent(id));
    DiagLog.info('API', 'close connection ' + id);
  }

  /** 关闭全部连接（DELETE /connections） */
  static async closeAllConnections(): Promise<void> {
    await ClashApi.request(http.RequestMethod.DELETE, '/connections');
    DiagLog.info('API', 'close all connections');
  }
}
