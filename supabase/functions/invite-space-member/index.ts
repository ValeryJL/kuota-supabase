import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const ALLOWED_ORIGINS = new Set([
  'https://kuota.valkery.com.ar',
  'http://localhost:5173',
  'http://127.0.0.1:5173',
]);

function getCorsHeaders(req: Request) {
  const origin = req.headers.get('Origin') ?? '';
  const allowOrigin = ALLOWED_ORIGINS.has(origin) ? origin : 'https://kuota.valkery.com.ar';
  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Vary': 'Origin',
  };
}

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function isAllowedRedirect(urlStr: unknown): urlStr is string {
  if (typeof urlStr !== 'string' || !urlStr) return false;
  try {
    const parsed = new URL(urlStr);
    return ALLOWED_ORIGINS.has(parsed.origin);
  } catch {
    return false;
  }
}

Deno.serve(async (req) => {
  const corsHeaders = getCorsHeaders(req);
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const userClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } },
    );

    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const body = await req.json();
    const invitedEmail = typeof body?.invitedEmail === 'string' ? body.invitedEmail.trim().toLowerCase() : '';
    const spaceId = typeof body?.spaceId === 'string' ? body.spaceId.trim() : '';
    const redirectTo = isAllowedRedirect(body?.redirectTo)
      ? body.redirectTo
      : 'https://kuota.valkery.com.ar/register';

    if (!invitedEmail || !EMAIL_RE.test(invitedEmail) || invitedEmail.length > 254) {
      return new Response(JSON.stringify({ error: 'Valid invitedEmail is required' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (!spaceId) {
      return new Response(JSON.stringify({ error: 'spaceId is required' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { data: ownedSpace, error: spaceError } = await userClient
      .from('payment_spaces')
      .select('id, name')
      .eq('id', spaceId)
      .eq('owner_id', user.id)
      .maybeSingle();

    if (spaceError || !ownedSpace) {
      return new Response(JSON.stringify({ error: 'Forbidden: not space owner' }), {
        status: 403,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { data: inviterProfile } = await userClient
      .from('profiles')
      .select('full_name')
      .eq('id', user.id)
      .maybeSingle();

    const safeSpaceName = String(ownedSpace.name || 'Espacio compartido').slice(0, 80);
    const safeInviterName = String(inviterProfile?.full_name || user.email || '').slice(0, 80);

    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    );

    const { error } = await supabaseAdmin.auth.admin.inviteUserByEmail(invitedEmail, {
      redirectTo,
      data: {
        invited_to_space: safeSpaceName,
        inviter_name: safeInviterName,
      },
    });

    if (error) {
      return new Response(
        JSON.stringify({
          sent: false,
          message: 'Invite recorded; user may already have an account.',
        }),
        {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        },
      );
    }

    return new Response(JSON.stringify({ sent: true }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    console.error('[invite-space-member] internal error:', err);
    return new Response(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
