export enum ConnectionState {
  IDLE = 'IDLE',
  CONNECTING = 'CONNECTING',
  CONNECTED = 'CONNECTED',
  FAILED = 'FAILED'
}

/**
 * 连接状态机（M0 占位）。
 * 真实实现在 M2：申请 VPN 权限 → 写 vpn-command.json → 拉起 ClashVpnAbility → 轮询 vpn-status.json。
 * 详见 docs/technical-plan.md 3.5。
 */
export class ConnectionService {
  private static state: ConnectionState = ConnectionState.IDLE;

  static getState(): ConnectionState {
    return ConnectionService.state;
  }

  static beginConnect(): ConnectionState {
    ConnectionService.state = ConnectionState.CONNECTING;
    return ConnectionService.state;
  }

  static disconnect(): ConnectionState {
    ConnectionService.state = ConnectionState.IDLE;
    return ConnectionService.state;
  }
}
