import type { FastifyInstance, FastifyRequest } from 'fastify';
import type { z } from 'zod';
import type { Pool, Queryable } from './db.ts';
import type { Messenger } from './messenger.ts';

export interface Ctx {
  app: FastifyInstance;
  pool: Pool;
  now: () => Date;
  messenger: Messenger;
  testOtp?: string;
}

/** An expected refusal. The apps translate `code`; `message` is for people reading logs. */
export class Refuse extends Error {
  status: number;
  code: string;
  constructor(status: number, code: string, message: string = code) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function parse<T extends z.ZodType>(schema: T, value: unknown): z.infer<T> {
  const r = schema.safeParse(value);
  if (!r.success) {
    const i = r.error.issues[0];
    throw new Refuse(400, 'bad_input', `${i?.path.join('.')}: ${i?.message}`);
  }
  return r.data;
}

declare module 'fastify' {
  interface FastifyRequest {
    userId: number;
  }
}

export const idParam = (req: FastifyRequest) => {
  const id = Number((req.params as Record<string, string>).id);
  if (!Number.isSafeInteger(id) || id < 1) throw new Refuse(404, 'not_found');
  return id;
};

export type { Pool, Queryable };
