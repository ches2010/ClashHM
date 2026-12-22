declare const nativeCore: {
  startVpn(sessionJson: string, fd: number): number;
  stopVpn(): number;
  reloadConfig(): number;
  validateConfig(yamlPath: string): string;
  version(): string;
  lastError(): string;
};

export default nativeCore;
