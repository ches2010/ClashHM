import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SessionStore, VpnCommand } from './SessionStore';
import { DiagLog } from './DiagLog';

interface CoreLogEntry {
  type?: string;
  payload?: string;
}

/**
 * 订阅 mihomo 控制器的 /logs?level=debug（WS），只把关键行落到 DiagLog（标签 CORE）：
 * DNS 劫持/解析、报错、超时、拒绝。用于诊断“连接后解析失败”“流量不进内核”等问题。
 */
export class CoreLogMonitor {
  private static ws: webSocket.WebSocket | null = null;
  private static desired: boolean = false;
  private static filesDir: string = '';
  private static retry: number = 0;
  private static retryTimer: number = -1;
  private static kept: number = 0;
  private static buffer: string[] = [];

  private static readonly KEYWORDS: string[] = [
    'error', 'Error', 'timeout', 'Timeout', 'failed', 'reject'
  ];

  private static describe(err: BusinessError): string {
    try {
      if (err !== null && err !== undefined && err.code !== undefined && err.message !== undefined) {
        return `code=${err.code} msg=${err.message}`;
      }
      return JSON.stringify(err);
    } catch (_e) {
      return String(err);
    }
  }

  private static connect(): void {
    if (!CoreLogMonitor.desired) {
      return;
    }
    const cmd: VpnCommand | undefined = SessionStore.readCommand(CoreLogMonitor.filesDir);
    if (cmd === undefined || cmd.secret.length === 0) {
      return;
    }
    const url: string =
      `ws://127.0.0.1:${cmd.controllerPort}/logs?token=${encodeURIComponent(cmd.secret)}&level=debug`;
    const ws: webSocket.WebSocket = webSocket.createWebSocket();
    CoreLogMonitor.ws = ws;
    ws.on('open', (err: BusinessError, value: Object): void => {
      if (err) {
        return;
      }
      CoreLogMonitor.retry = 0;
      DiagLog.info('CORE', 'core log stream connected');
    });
    ws.on('message', (err: BusinessError, value: string | ArrayBuffer): void => {
      if (err) {
        return;
      }
      try {
        const text: string = value as string;
        let typ: string = '';
        let payload: string = text;
        try {
          const entry: CoreLogEntry = JSON.parse(text) as CoreLogEntry;
          if (entry.type !== undefined) {
            typ = entry.type;
          }
          if (entry.payload !== undefined) {
            payload = entry.payload;
          }
        } catch (_e) {
        }
        let keep: boolean = typ === 'warning' || typ === 'error' || typ === 'fatal';
        if (!keep && payload.indexOf('hijack') >= 0) {
          keep = true;
        }
        if (!keep) {
          for (const k of CoreLogMonitor.KEYWORDS) {
            if (payload.indexOf(k) >= 0) {
              keep = true;
              break;
            }
          }
        }
        if (!keep || CoreLogMonitor.kept >= 400) {
          return;
        }
        CoreLogMonitor.kept = CoreLogMonitor.kept + 1;
        let line: string = payload;
        if (line.length > 300) {
          line = line.substring(0, 300);
        }
        const lineText: string = (typ.length > 0 ? '[' + typ + '] ' : '') + line;
        DiagLog.info('CORE', lineText);
        const buf: string[] = CoreLogMonitor.buffer.slice();
        buf.push(lineText);
        while (buf.length > 60) {
          buf.shift();
        }
        CoreLogMonitor.buffer = buf;
      } catch (_e) {
      }
    });
    ws.on('close', (err: BusinessError, value: webSocket.CloseResult): void => {
      CoreLogMonitor.scheduleReconnect();
    });
    ws.on('error', (err: BusinessError): void => {
      DiagLog.warn('CORE', 'core log error: ' + CoreLogMonitor.describe(err));
      CoreLogMonitor.scheduleReconnect();
    });
    ws.connect(url, (err: BusinessError, ok: boolean): void => {
      if (err) {
        DiagLog.warn('CORE', 'core log connect err: ' + CoreLogMonitor.describe(err));
        CoreLogMonitor.scheduleReconnect();
      }
    });
  }

  private static scheduleReconnect(): void {
    if (!CoreLogMonitor.desired || CoreLogMonitor.retryTimer >= 0) {
      return;
    }
    const delays: number[] = [2000, 4000, 8000];
    const idx: number = Math.min(CoreLogMonitor.retry, delays.length - 1);
    const wait: number = delays[idx];
    CoreLogMonitor.retry = CoreLogMonitor.retry + 1;
    CoreLogMonitor.retryTimer = setTimeout((): void => {
      CoreLogMonitor.retryTimer = -1;
      CoreLogMonitor.connect();
    }, wait);
  }

  static start(filesDir: string): void {
    CoreLogMonitor.stop();
    CoreLogMonitor.filesDir = filesDir;
    CoreLogMonitor.desired = true;
    CoreLogMonitor.retry = 0;
    CoreLogMonitor.kept = 0;
    CoreLogMonitor.buffer = [];
    CoreLogMonitor.connect();
  }

  static recent(): string[] {
    return CoreLogMonitor.buffer;
  }

  static stop(): void {
    CoreLogMonitor.desired = false;
    if (CoreLogMonitor.retryTimer >= 0) {
      clearTimeout(CoreLogMonitor.retryTimer);
      CoreLogMonitor.retryTimer = -1;
    }
    const ws: webSocket.WebSocket | null = CoreLogMonitor.ws;
    CoreLogMonitor.ws = null;
    if (ws === null) {
      return;
    }
    try {
      ws.close((err: BusinessError, ok: boolean): void => {
      });
    } catch (_e) {
    }
  }
}
