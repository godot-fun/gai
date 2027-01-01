import { HttpError, HttpStatus, requireObject, requireString, type JsonObject } from "../http";
import { mcpService } from "../services/mcp-service";
import { errorMessage } from "../utils";

export async function listTools() {
  return { tools: await mcpService.listTools() };
}

export async function callTool(body: JsonObject) {
  const server = requireString(body.server, "server");
  const name = requireString(body.name, "name");
  const args = body.arguments === undefined ? {} : requireObject(body.arguments);
  try {
    return await mcpService.callTool(server, name, args);
  } catch (error) {
    throw new HttpError(HttpStatus.BAD_GATEWAY, "MCP_CALL_FAILED", errorMessage(error));
  }
}
