import { optionalPositiveNumber, requireString, type JsonObject } from "../http";
import { animationService } from "../services/animation-service";

export function openAnimation(body: JsonObject) {
  const htmlPath = requireString(body.htmlPath, "htmlPath");
  const duration = optionalPositiveNumber(body.duration, "duration");
  return animationService.open(htmlPath, duration);
}

export function playAnimation() {
  return animationService.play();
}

export async function closeAnimation() {
  await animationService.close();
  return { status: "closed" };
}
