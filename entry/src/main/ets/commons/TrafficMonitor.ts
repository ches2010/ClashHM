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
 * 鉴权：mihomo 对 websocket 支持 ?token=<secret>（见 hub/route/server.go）。
 * 只在 CONNECTED 期间启动，断开/离开页面即 close。
 */
export class TrafficMonitor {
  private static ws: webSocket.WebSocket | null = null;

  static start(filesDir: string, onSample: (sample: TrafficSample) => void): void {
    TrafficMonitor.stop();
    const cmd: VpnCommand | undefined = SessionStore.readCommand(filesDir);
    if (cmd === undefined || cmd.secret.length === 0) {
      DiagLog.warn('WS', 'no controller secret, skip traffic');
      return;
    }
    const url: string = `ws://127.0.0.1:${cmd.controllerPort}/traffic?token=${encodeURIComponent(cmd.secret)}`;
    const ws: webSocket.WebSocket = webSocket.createWebSocket();
    TrafficMonitor.ws = ws;

    ws.on('open', (err: BusinessError, value: Object): void => {
      if (err) {
        DiagLog.warn('WS', 'open err: ' + String(err));
        return;
      }
      DiagLog.info('WS', 'traffic connected');
    });
    ws.on('message', (err: BusinessError, value: string | ArrayBuffer): void => {
      if (err) {
        return;
      }
      try {
        const text: string = value as string;
        const sample: TrafficSample = JSON.parse(text) as TrafficSample;
        onSample(sample);
      } catch (_e) {
      }
    });
    ws.on('close', (err: BusinessError, value: webSocket.CloseResult): void => {
      DiagLog.info('WS', 'traffic closed');
    });
    ws.on('error', (err: BusinessError): void => {
      DiagLog.warn('WS', 'traffic error: ' + String(err));
    });
    ws.connect(url, (err: BusinessError, ok: boolean): void => {
      if (err) {
        DiagLog.warn('WS', 'connect err: ' + String(err));
      }
    });
  }

  static stop(): void {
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
