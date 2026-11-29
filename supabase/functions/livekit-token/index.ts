import { createClient } from "npm:@supabase/supabase-js@2";
import { AccessToken } from "npm:livekit-server-sdk@2";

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

function toWebSocketUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim().replace(/\/+$/, "");
  if (trimmed.startsWith("https://")) {
    return `wss://${trimmed.slice("https://".length)}`;
  }
  if (trimmed.startsWith("http://")) {
    return `ws://${trimmed.slice("http://".length)}`;
  }
  return trimmed;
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

  let body: { code?: unknown };
  try {
    body = await req.json();
  } catch {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Invalid JSON payload." },
      400,
    );
  }

  const rawCode = typeof body.code === "string" ? body.code.trim().toLowerCase() : "";
  if (!rawCode) {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Meeting code is required." },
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

  const { data: preview, error: previewError } = await supabase.rpc(
    "get_meeting_preview",
    { p_code: rawCode },
  );

  if (previewError) {
    const msg = (previewError.message ?? "").toUpperCase();
    if (msg.includes("MEETING_NOT_FOUND")) {
      return jsonResponse(
        { code: "MEETING_NOT_FOUND", message: "Meeting not found. Check the code and try again." },
        404,
      );
    }
    if (msg.includes("MEETING_ENDED")) {
      return jsonResponse(
        { code: "MEETING_ENDED", message: "This meeting has ended." },
        410,
      );
    }
    return jsonResponse(
      { code: "MEETING_LOOKUP_FAILED", message: "Unable to verify meeting." },
      500,
    );
  }

  const meetingId =
    preview && typeof preview === "object" && "id" in preview && typeof preview.id === "string"
      ? preview.id
      : "";
  const meetingStatus =
    preview && typeof preview === "object" && "status" in preview && typeof preview.status === "string"
      ? preview.status
      : "";

  if (!meetingId) {
    return jsonResponse(
      { code: "MEETING_NOT_FOUND", message: "Meeting not found. Check the code and try again." },
      404,
    );
  }

  if (meetingStatus === "ended") {
    return jsonResponse(
      { code: "MEETING_ENDED", message: "This meeting has ended." },
      410,
    );
  }

  const { data: isMember, error: memberError } = await supabase.rpc(
    "is_meeting_member",
    { m_id: meetingId },
  );

  if (memberError || isMember !== true) {
    return jsonResponse(
      { code: "NOT_ADMITTED", message: "You are not admitted to this meeting." },
      403,
    );
  }

  const { data: profile } = await supabase
    .from("profiles")
    .select("display_name")
    .eq("id", user.id)
    .maybeSingle();

  const metadataName =
    user.user_metadata && typeof user.user_metadata.display_name === "string"
      ? user.user_metadata.display_name.trim()
      : "";
  const displayName =
    (profile?.display_name && profile.display_name.trim()) ||
    metadataName ||
    user.email ||
    "Participant";

  const accessToken = new AccessToken(livekitApiKey, livekitApiSecret, {
    identity: user.id,
    name: displayName,
    ttl: 7200,
  });

  accessToken.addGrant({
    roomJoin: true,
    room: meetingId,
    canPublish: true,
    canSubscribe: true,
    canPublishData: true,
  });

  const token = await accessToken.toJwt();

  return jsonResponse({
    token,
    url: toWebSocketUrl(livekitUrl),
    room: meetingId,
  });
});
