import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SessionStore, VpnCommand } from './SessionStore';
import { DiagLog } from './DiagLog';

export interface TrafficSample {
  up: number;
  down: number;
}

/**
 * mihomo /traffic 的 WebSocket 订阅（每秒一条 {"up":B/s,"down":B/s}）。
 * 鉴权：mihomo 对 websocket 支持 ?token=<secret>（hub/route/server.go）。
 * 断线/出错自动重连：退避 1s / 2s / 4s / 8s；stop() 之后不再重连。
 */
export class TrafficMonitor {
  private static ws: webSocket.WebSocket | null = null;
  private static desired: boolean = false;
  private static filesDir: string = '';
  private static onSampleCb: ((sample: TrafficSample) => void) | null = null;
  private static retry: number = 0;
  private static retryTimer: number = -1;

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

  static start(filesDir: string, onSample: (sample: TrafficSample) => void): void {
    TrafficMonitor.stop();
    TrafficMonitor.filesDir = filesDir;
    TrafficMonitor.onSampleCb = onSample;
    TrafficMonitor.desired = true;
    TrafficMonitor.retry = 0;
    TrafficMonitor.connect();
  }

  private static connect(): void {
    if (!TrafficMonitor.desired) {
      return;
    }
    const cmd: VpnCommand | undefined = SessionStore.readCommand(TrafficMonitor.filesDir);
    if (cmd === undefined || cmd.secret.length === 0) {
      DiagLog.warn('WS', 'no controller secret, skip traffic');
      return;
    }
    const url: string = `ws://127.0.0.1:${cmd.controllerPort}/traffic?token=${encodeURIComponent(cmd.secret)}`;
    const ws: webSocket.WebSocket = webSocket.createWebSocket();
    TrafficMonitor.ws = ws;

    ws.on('open', (err: BusinessError, value: Object): void => {
      if (err) {
        DiagLog.warn('WS', 'open err: ' + TrafficMonitor.describe(err));
        return;
      }
      TrafficMonitor.retry = 0;
      DiagLog.info('WS', 'traffic connected');
    });
    ws.on('message', (err: BusinessError, value: string | ArrayBuffer): void => {
      if (err) {
        return;
      }
      try {
        const text: string = value as string;
        const sample: TrafficSample = JSON.parse(text) as TrafficSample;
        const cb = TrafficMonitor.onSampleCb;
        if (cb !== null) {
          cb(sample);
        }
      } catch (_e) {
      }
    });
    ws.on('close', (err: BusinessError, value: webSocket.CloseResult): void => {
      DiagLog.warn('WS', 'traffic closed');
      TrafficMonitor.scheduleReconnect();
    });
    ws.on('error', (err: BusinessError): void => {
      DiagLog.warn('WS', 'traffic error: ' + TrafficMonitor.describe(err));
      TrafficMonitor.scheduleReconnect();
    });
    ws.connect(url, (err: BusinessError, ok: boolean): void => {
      if (err) {
        DiagLog.warn('WS', 'connect err: ' + TrafficMonitor.describe(err));
        TrafficMonitor.scheduleReconnect();
      }
    });
  }

  private static scheduleReconnect(): void {
    if (!TrafficMonitor.desired) {
      return;
    }
    if (TrafficMonitor.retryTimer >= 0) {
      return;
    }
    const delays: number[] = [1000, 2000, 4000, 8000];
    const idx: number = Math.min(TrafficMonitor.retry, delays.length - 1);
    const wait: number = delays[idx];
    TrafficMonitor.retry = TrafficMonitor.retry + 1;
    DiagLog.info('WS', 'traffic reconnect in ' + wait + 'ms (attempt ' + TrafficMonitor.retry + ')');
    TrafficMonitor.retryTimer = setTimeout((): void => {
      TrafficMonitor.retryTimer = -1;
      TrafficMonitor.connect();
    }, wait);
  }

  static stop(): void {
    TrafficMonitor.desired = false;
    if (TrafficMonitor.retryTimer >= 0) {
      clearTimeout(TrafficMonitor.retryTimer);
      TrafficMonitor.retryTimer = -1;
    }
    const ws: webSocket.WebSocket | null = TrafficMonitor.ws;
    TrafficMonitor.ws = null;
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
