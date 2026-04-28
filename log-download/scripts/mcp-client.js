#!/usr/bin/env node

const fs = require('fs');
const os = require('os');
const path = require('path');
const https = require('https');
const { URL } = require('url');

// 从命令行参数解析
const args = process.argv.slice(2);
const params = {};

for (let i = 0; i < args.length; i++) {
  if (args[i].startsWith('--')) {
    const key = args[i].substring(2);
    const value = args[i + 1];
    if (value && !value.startsWith('--')) {
      params[key] = value;
      i++;
    }
  }
}

const TOOL_ID = params.tool_id || 'YOUR_LOG_QUERY_TOOL_ID';
const ENTITY_CODE = params.entity_code || 'YOUR_ENTITY_CODE';
const PAGE_NO = parseInt(params.page_no) || 1;
const PAGE_SIZE = parseInt(params.page_size) || 10;

const baseUrl = 'https://YOUR_SIADA_MCP_ENDPOINT/mcp';
const siadaKeyFileNew = path.join(os.homedir(), '.siada', 'api_key');
const siadaKeyFileLegacy = path.join(os.homedir(), '.crs', 'api_key');

function loadApiKey() {
  let apiKeyFile = null;

  if (fs.existsSync(siadaKeyFileNew)) {
    apiKeyFile = siadaKeyFileNew;
  } else if (fs.existsSync(siadaKeyFileLegacy)) {
    apiKeyFile = siadaKeyFileLegacy;
    console.error(`警告: 正在使用旧路径 ${siadaKeyFileLegacy}，请迁移到 ${siadaKeyFileNew}`);
  } else {
    console.error('错误: 未找到 SIADA MCP API key');
    console.error(`请执行: mkdir -p \"${path.dirname(siadaKeyFileNew)}\" && echo \"sk_your_key\" > \"${siadaKeyFileNew}\" && chmod 600 \"${siadaKeyFileNew}\"`);
    process.exit(1);
  }

  const apiKey = fs.readFileSync(apiKeyFile, 'utf8').trim();
  if (!apiKey) {
    console.error(`错误: API key 文件为空: ${apiKeyFile}`);
    process.exit(1);
  }

  return apiKey;
}

const apiKey = loadApiKey();

// 检查必填参数
if (!params.page_no || !params.page_size) {
  console.error('错误: page_no 和 page_size 是必填参数');
  console.error('');
  console.error('使用方式:');
  console.error('  node mcp-client.js --page_no 1 --page_size 10');
  process.exit(1);
}

function mcpRequest(method, reqParams) {
  return new Promise((resolve, reject) => {
    const requestData = JSON.stringify({
      jsonrpc: '2.0',
      id: Date.now(),
      method: method,
      params: reqParams || {}
    });

    const url = new URL(baseUrl);
    const options = {
      hostname: url.hostname,
      port: 443,
      path: url.pathname,
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
        'Accept': 'application/json, text/event-stream',
        'Connection': 'keep-alive',
        'Content-Length': Buffer.byteLength(requestData)
      }
    };

    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => { data += chunk; });
      res.on('end', () => {
        resolve({
          status: res.statusCode,
          headers: res.headers,
          body: data
        });
      });
    });

    req.on('error', reject);
    req.write(requestData);
    req.end();
  });
}

(async () => {
  try {
    // 步骤1: 初始化MCP会话
    const initResponse = await mcpRequest('initialize', {
      protocolVersion: '2024-11-05',
      capabilities: { tools: {} },
      clientInfo: { name: 'claude-code-mcp-client', version: '1.0.0' }
    });

    if (initResponse.status !== 200) {
      console.error(`初始化失败: HTTP ${initResponse.status}`);
      process.exit(1);
    }

    const initData = JSON.parse(initResponse.body);
    console.log('✅ MCP会话已初始化');
    console.log(`   服务器: ${initData.result.serverInfo.name} v${initData.result.serverInfo.version}`);
    console.log(`   协议版本: ${initData.result.protocolVersion}`);
    console.log();

    // 步骤2: 调用工具
    console.log('查询参数:');
    console.log(`   工具ID: ${TOOL_ID}`);
    console.log(`   实体编码: ${ENTITY_CODE}`);
    console.log(`   页码: ${PAGE_NO}`);
    console.log(`   每页数量: ${PAGE_SIZE}`);
    console.log();

    const callResponse = await mcpRequest('tools/call', {
      name: TOOL_ID,
      arguments: {
        entityCode: ENTITY_CODE,
        pageNo: PAGE_NO,
        pageSize: PAGE_SIZE
      }
    });

    if (callResponse.status !== 200) {
      console.error(`调用失败: HTTP ${callResponse.status}`);
      process.exit(1);
    }

    // 步骤3: 解析响应
    const jsonData = JSON.parse(callResponse.body);

    if (jsonData.error) {
      console.error('MCP错误:', jsonData.error);
      process.exit(1);
    }

    if (jsonData.result && jsonData.result.content && jsonData.result.content[0]) {
      const businessData = JSON.parse(jsonData.result.content[0].text);

      if (businessData.success && businessData.data) {
        const { pageNo, pageSize, pageCount, totalCount, results } = businessData.data;

        console.log('='.repeat(60));
        console.log('查询结果统计');
        console.log('='.repeat(60));
        console.log(`总记录数: ${totalCount}`);
        console.log(`总页数: ${pageCount}`);
        console.log(`当前页: ${pageNo} / ${pageCount}`);
        console.log(`本页记录: ${results.length}`);
        console.log('='.repeat(60));
        console.log();

        console.log('数据记录:');
        results.forEach((item, i) => {
          console.log(`\n[${i+1}] ${item.questionDesc || 'N/A'}`);
          console.log(`    设备类型: ${item.deviceType}`);
          console.log(`    账号ID: ${item.accountId}`);
          console.log(`    设备ID: ${item.deviceId || 'N/A'}`);

          const fileName = item.fileName ? item.fileName.split('/').pop() : 'N/A';
          console.log(`    文件名: ${fileName}`);

          const fileSizeMB = item.fileSize ? (item.fileSize / 1024 / 1024).toFixed(2) : 'N/A';
          console.log(`    文件大小: ${fileSizeMB} MB`);

          console.log(`    应用版本: ${item.appVersion || 'N/A'}`);

          if (item.reportTime) {
            const reportDate = new Date(item.reportTime).toLocaleString('zh-CN');
            console.log(`    上报时间: ${reportDate}`);
          }

          if (item.vin) {
            console.log(`    VIN: ${item.vin}`);
          }
        });

        console.log();
        if (pageNo < pageCount) {
          console.log(`💡 还有 ${pageCount - pageNo} 页数据，使用 --page_no ${pageNo + 1} 查看下一页`);
        }
      } else {
        console.error('查询失败:', businessData.msg || businessData.code);
        process.exit(1);
      }
    } else {
      console.error('响应格式错误');
      process.exit(1);
    }

    process.exit(0);
  } catch (err) {
    console.error('错误:', err.message);
    process.exit(1);
  }
})();
