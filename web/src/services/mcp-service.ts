import { readFile } from "node:fs/promises";
import { Client, StreamableHTTPClientTransport, type Tool } from "@modelcontextprotocol/client";
import { StdioClientTransport } from "@modelcontextprotocol/client/stdio";
import { config } from "../config";
import { hasErrorCode, sanitizeName } from "../utils";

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

type McpServerConfig = StdioServer | HttpServer;

interface McpConfig {
  servers?: Record<string, McpServerConfig>;
}

interface Connection {
  client: Client;
  tools: Tool[];
}

/** One entry of `GET /mcp/tools`, named the way the agent's tool registry wants it. */
interface ToolDescription {
  server: string;
  name: string;
  qualifiedName: string;
  description: string;
  inputSchema: Tool["inputSchema"];
}

export class McpService {
  private readonly connections = new Map<string, Connection>();
  private loading: Promise<void> | null = null;

  async listTools(): Promise<ToolDescription[]> {
    await this.ensureConnected();
    const tools: ToolDescription[] = [];
    for (const [server, connection] of this.connections) {
      for (const tool of connection.tools) tools.push(describeTool(server, tool));
    }
    return tools;
  }

  async callTool(server: string, name: string, args: Record<string, unknown>): Promise<unknown> {
    await this.ensureConnected();
    const connection = this.connections.get(server);
    if (connection === undefined) throw new Error(`Unknown MCP server: ${server}`);
    return connection.client.callTool({ name, arguments: args });
  }

  async close(): Promise<void> {
    this.loading = null;
    const closing = [];
    for (const connection of this.connections.values()) closing.push(connection.client.close());
    await Promise.allSettled(closing);
    this.connections.clear();
  }

  /** Connects every configured server once; concurrent callers await the same attempt. */
  private ensureConnected(): Promise<void> {
    if (!this.loading) this.loading = this.connect();
    return this.loading;
  }

  private async connect(): Promise<void> {
    try {
      const servers = await readServers(config.mcpConfigPath);
      for (const [name, server] of Object.entries(servers)) {
        const client = new Client({ name: "gai", version: "1.0.0" }, { versionNegotiation: { mode: "auto" } });
        await client.connect(createTransport(server));
        const connection: Connection = { client, tools: [] };
        this.connections.set(name, connection);
        const result = await client.listTools();
        connection.tools = result.tools;
      }
    } catch (error) {
      await this.close();
      throw error;
    }
  }
}

async function readServers(path: string): Promise<Record<string, McpServerConfig>> {
  try {
    const text = await readFile(path, "utf8");
    const settings: McpConfig = JSON.parse(text);
    return settings.servers ?? {};
  } catch (error) {
    if (hasErrorCode(error, "ENOENT")) return {};
    throw error;
  }
}

function createTransport(server: McpServerConfig) {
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
