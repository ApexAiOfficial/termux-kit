'use strict';

const fastify = require('fastify')({ logger: false });
const port = Number(process.env.PORT || process.env.NODE_API_PORT || 3000);

fastify.get('/', async () => ({
  ok: true,
  service: 'general-purpose-termux-node-api-example'
}));

fastify.get('/health', async () => ({
  ok: true,
  uptime: process.uptime()
}));

fastify.listen({ host: '127.0.0.1', port }, (err, address) => {
  if (err) {
    console.error(err);
    process.exit(1);
  }
  console.log(`General Purpose Termux Kit Node API listening at ${address}`);
});
