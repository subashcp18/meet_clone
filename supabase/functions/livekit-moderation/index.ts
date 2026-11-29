import { createClient } from "npm:@supabase/supabase-js@2";
import { RoomServiceClient, TrackType } from "npm:livekit-server-sdk@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

function toHttpUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim().replace(/\/+$/, "");
  if (trimmed.startsWith("wss://")) {
    return `https://${trimmed.slice("wss://".length)}`;
  }
  if (trimmed.startsWith("ws://")) {
    return `http://${trimmed.slice("ws://".length)}`;
  }
  return trimmed;
}

function isNotFoundError(err: unknown): boolean {
  if (!err || typeof err !== "object") {
    return false;
  }
  const maybeStatus = "status" in err ? err.status : undefined;
  if (maybeStatus === 404) {
    return true;
  }
  const message =
    "message" in err && typeof err.message === "string"
      ? err.message.toLowerCase()
      : String(err).toLowerCase();
  return (
    message.includes("not found") ||
    message.includes("does not exist") ||
    message.includes("not_found")
  );
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse(
      { code: "METHOD_NOT_ALLOWED", message: "Method not allowed." },
      405,
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const livekitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
  const livekitApiKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
  const livekitApiSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";

  if (!supabaseUrl || !supabaseAnonKey || !livekitUrl || !livekitApiKey || !livekitApiSecret) {
    return jsonResponse(
      { code: "SERVER_MISCONFIGURED", message: "Missing server configuration." },
      500,
    );
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return jsonResponse(
      { code: "UNAUTHORIZED", message: "Missing authorization header." },
      401,
    );
  }

  let body: { action?: unknown; meetingId?: unknown; userId?: unknown };
  try {
    body = await req.json();
  } catch {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Invalid JSON payload." },
      400,
    );
  }

  const action = typeof body.action === "string" ? body.action.trim() : "";
  const meetingId = typeof body.meetingId === "string" ? body.meetingId.trim() : "";
  const userId = typeof body.userId === "string" ? body.userId.trim() : "";

  if (!meetingId || !["mute", "remove", "end"].includes(action)) {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Invalid moderation request." },
      400,
    );
  }

  if ((action === "mute" || action === "remove") && !userId) {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Target userId is required." },
      400,
    );
  }

  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    global: {
      headers: { Authorization: authHeader },
    },
  });

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    return jsonResponse(
      { code: "UNAUTHORIZED", message: "Your session has expired. Please sign in again." },
      401,
    );
  }

  const { data: isHost, error: hostError } = await supabase.rpc(
    "is_meeting_host",
    { m_id: meetingId },
  );

  if (hostError || isHost !== true) {
    return jsonResponse(
      { code: "NOT_HOST", message: "Only the host can do that." },
      403,
    );
  }

  const roomService = new RoomServiceClient(
    toHttpUrl(livekitUrl),
    livekitApiKey,
    livekitApiSecret,
  );

  try {
    if (action === "mute") {
      try {
        const participant = await roomService.getParticipant(meetingId, userId);
        const audioTracks = participant.tracks.filter(
          (track) => track.type === TrackType.AUDIO,
        );
        for (const track of audioTracks) {
          try {
            await roomService.mutePublishedTrack(
              meetingId,
              userId,
              track.sid,
              true,
            );
          } catch (trackErr) {
            if (!isNotFoundError(trackErr)) {
              throw trackErr;
            }
          }
        }
      } catch (err) {
        if (!isNotFoundError(err)) {
          throw err;
        }
      }
      return jsonResponse({ ok: true });
    }

    if (action === "remove") {
      try {
        await roomService.removeParticipant(meetingId, userId);
      } catch (err) {
        if (!isNotFoundError(err)) {
          throw err;
        }
      }
      return jsonResponse({ ok: true });
    }

    try {
      await roomService.deleteRoom(meetingId);
    } catch (err) {
      if (!isNotFoundError(err)) {
        throw err;
      }
    }
    return jsonResponse({ ok: true });
  } catch (err) {
    const message =
      err && typeof err === "object" && "message" in err && typeof err.message === "string"
        ? err.message
        : "Moderation action failed.";
    return jsonResponse(
      { code: "MODERATION_FAILED", message },
      500,
    );
  }
});
