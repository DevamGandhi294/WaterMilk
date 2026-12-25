export interface Messenger {
  otp(phone: string, code: string): Promise<void>;
  notify(phone: string, text: string): Promise<void>;
}

/** Writes messages to the server log. Used until a WhatsApp provider is connected. */
export const logMessenger: Messenger = {
  async otp(phone, code) {
    console.log(`[test login] ${phone} code ${code}`);
  },
  async notify(phone, text) {
    console.log(`[message] ${phone}: ${text}`);
  },
};
