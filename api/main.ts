import 'reflect-metadata';
import {
  Controller,
  Get,
  Inject,
  Module,
  NotFoundException,
  BadRequestException,
  Param,
  Query,
  ServiceUnavailableException,
  OnApplicationShutdown,
} from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import sql from 'mssql';
import { join } from 'node:path';

function numberParam(value: string) {
  if (!/^[1-9]\d{0,8}$/.test(value)) throw new BadRequestException('Expected a positive number.');
  return Number(value);
}
function nameParam(value: string, limit = 255) {
  if (typeof value !== 'string' || !value.trim() || value.length > limit)
    throw new BadRequestException('Invalid name.');
  return value;
}

@Controller()
class Explorer implements OnApplicationShutdown {
  constructor(@Inject('SQL') private readonly pool: sql.ConnectionPool) {}
  async onApplicationShutdown() {
    await this.pool.close();
  }

  @Get('health')
  async health() {
    try {
      await this.pool
        .request()
        .query(
          "IF ISNULL(HAS_PERMS_BY_NAME('hosting.explore','OBJECT','EXECUTE'),0)=0 THROW 50000, 'Not ready', 1;",
        );
      return { status: 'ok' };
    } catch {
      throw new ServiceUnavailableException();
    }
  }

  private async result(req: sql.Request, procedure: string) {
    const data = await req.execute(procedure).catch(() => {
      throw new ServiceUnavailableException('Database unavailable');
    });
    const row = data.recordset?.[0];
    if (!row) throw new NotFoundException('Sample not found.');
    return JSON.parse(row.payload);
  }

  @Get('api/repos/:id')
  repo(@Param('id') id: string) {
    return this.result(this.pool.request().input('repo', sql.Int, numberParam(id)), 'hosting.explore');
  }

  @Get('api/repos/:id/compare')
  compare(@Param('id') id: string, @Query('base') base: string, @Query('head') head: string) {
    return this.result(
      this.pool
        .request()
        .input('repo', sql.Int, numberParam(id))
        .input('base', sql.VarChar(255), nameParam(base))
        .input('head', sql.VarChar(255), nameParam(head)),
      'hosting.compare_refs',
    );
  }

  @Get('api/repos/:id/pulls/:number/preview')
  preview(
    @Param('id') id: string,
    @Param('number') number: string,
    @Query('merger') merger: string,
    @Query('approval') approval?: string,
  ) {
    return this.result(
      this.pool
        .request()
        .input('repo', sql.Int, numberParam(id))
        .input('number', sql.Int, numberParam(number))
        .input('merger', sql.NVarChar(100), nameParam(merger, 100))
        .input('approval', sql.NVarChar(100), approval === undefined ? null : nameParam(approval, 100)),
      'hosting.preview',
    );
  }
}

@Module({
  controllers: [Explorer],
  providers: [
    {
      provide: 'SQL',
      useFactory: async () => {
        const pool = new sql.ConnectionPool({
          server: process.env.DB_HOST || 'db',
          database: 'BranchlineDemo',
          user: 'branchline_reader',
          password: process.env.DB_PASSWORD,
          options: { encrypt: true, trustServerCertificate: true },
          pool: { max: 8, min: 0 },
          requestTimeout: 10000,
        });
        pool.on('error', () => console.error('SQL connection lost'));
        return pool.connect();
      },
    },
  ],
})
class AppModule {}

async function start() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, { bodyParser: false });
  app.disable('x-powered-by');
  app.enableShutdownHooks();
  app.useStaticAssets(join(__dirname, '../web/out'));
  await app.listen(Number(process.env.PORT || 3000), '0.0.0.0');
}
void start();
