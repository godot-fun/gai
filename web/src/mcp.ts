import { readFile } from "node:fs/promises";
import { Client, StreamableHTTPClientTransport, type Tool } from "@modelcontextprotocol/client";
import { StdioClientTransport } from "@modelcontextprotocol/client/stdio";
import { config } from "./config";
import { hasErrorCode, sanitizeName } from "./utils";

interface StdioServer {
  transport: "stdio";
  command: string;
  args?: string[];
  cwd?: string;
  env?: Record<string, string>;
}

interface HttpServer {
  transport: "http";
  url: string;
  headers?: Record<string, string>;
}

type Servers = Record<string, StdioServer | HttpServer>;

/** One entry of `GET /mcp/tools`, named the way the agent's tool registry wants it. */
interface ToolDescription {
  server: string;
  name: string;
  qualifiedName: string;
  description: string;
  inputSchema: Tool["inputSchema"];
}

export class McpService {
  private readonly clients = new Map<string, Client>();
  private toolList: Promise<ToolDescription[]> | null = null;

  constructor(private readonly configPath = config.mcpConfigPath) {}

  /** Concurrent requests share one connection attempt and the resulting tool list. */
  listTools(): Promise<ToolDescription[]> {
    if (!this.toolList) this.toolList = this.connect();
    return this.toolList;
  }

  async callTool(server: string, name: string, args: Record<string, unknown>): Promise<unknown> {
    await this.listTools();
    const client = this.clients.get(server);
    if (!client) throw new Error(`Unknown MCP server: ${server}`);
    return client.callTool({ name, arguments: args });
  }

  async close(): Promise<void> {
    this.toolList = null;
    const closing = [];
    for (const client of this.clients.values()) closing.push(client.close());
    this.clients.clear();
    await Promise.allSettled(closing);
  }

  private async connect(): Promise<ToolDescription[]> {
    const tools: ToolDescription[] = [];
    try {
      const servers = await readServers(this.configPath);
      for (const [name, server] of Object.entries(servers)) {
        const client = new Client({ name: "gai", version: "1.0.0" }, { versionNegotiation: { mode: "auto" } });
        await client.connect(createTransport(server));
        this.clients.set(name, client);
        const result = await client.listTools();
        for (const tool of result.tools) tools.push(describeTool(name, tool));
      }
      return tools;
    } catch (error) {
      await this.close();
      throw error;
    }
  }
}

async function readServers(path: string): Promise<Servers> {
  try {
    const text = await readFile(path, "utf8");
    const settings: { servers?: Servers } = JSON.parse(text);
    return settings.servers ?? {};
  } catch (error) {
    if (hasErrorCode(error, "ENOENT")) return {};
    throw error;
  }
}

function createTransport(server: StdioServer | HttpServer) {
  if (server.transport === "stdio") {
    const { command, args, cwd, env } = server;
    return new StdioClientTransport({ command, args, cwd, env });
  }
  const requestInit = { headers: server.headers };
  return new StreamableHTTPClientTransport(new URL(server.url), { requestInit });
}

/** One tool as the agent sees it: namespaced name plus the description and schema, passed through. */
function describeTool(server: string, tool: Tool): ToolDescription {
  return {
    server,
    name: tool.name,
    qualifiedName: `mcp__${sanitizeName(server)}__${sanitizeName(tool.name)}`,
    description: tool.description ?? "",
    inputSchema: tool.inputSchema,
  };
}

export const mcpService = new McpService();
