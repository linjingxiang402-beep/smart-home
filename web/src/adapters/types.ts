import type { Command, StateMap } from '../../../shared/types';

/**
 * 界面只和这个接口打交道。
 * 第一阶段用 MockAdapter（模拟数据），以后换成 TuyaAdapter（通过 Worker 调涂鸦云），界面代码不用改。
 */
export interface DeviceAdapter {
  /** 适配器名称，显示在设置里 */
  readonly label: string;
  /** 是否模拟模式 */
  readonly isMock: boolean;

  /** 登录，成功返回 token */
  login(password: string): Promise<string>;
  /** 检查 token 是否仍然有效 */
  checkToken(token: string): Promise<boolean>;
  setToken(token: string | null): void;

  /** 读取全部设备状态（轮询用） */
  getStates(): Promise<StateMap>;
  /** 下发指令 */
  send(cmd: Command): Promise<void>;
}

export class AuthError extends Error {
  constructor(message = '登录已失效，请重新登录') {
    super(message);
    this.name = 'AuthError';
  }
}
