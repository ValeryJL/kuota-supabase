import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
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

    const { invitedEmail, spaceId, spaceName, inviterName, redirectTo } = await req.json();
    if (!invitedEmail) {
      return new Response(JSON.stringify({ error: 'invitedEmail is required' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (spaceId) {
      const { data: ownedSpace, error: spaceError } = await userClient
        .from('payment_spaces')
        .select('id')
        .eq('id', spaceId)
        .eq('owner_id', user.id)
        .maybeSingle();
      if (spaceError || !ownedSpace) {
        return new Response(JSON.stringify({ error: 'Forbidden: not space owner' }), {
          status: 403,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    );

    const { data, error } = await supabaseAdmin.auth.admin.inviteUserByEmail(invitedEmail, {
      redirectTo: redirectTo || undefined,
      data: {
        invited_to_space: spaceName || 'Espacio compartido',
        inviter_name: inviterName || '',
      },
    });

    if (error) {
      // If user already exists, inviteUserByEmail returns an error; treat as already_registered
      const alreadyExists = error.message.toLowerCase().includes('already been registered');
      return new Response(
        JSON.stringify({
          sent: false,
          alreadyRegistered: alreadyExists,
          message: error.message,
        }),
        {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        },
      );
    }

    return new Response(JSON.stringify({ sent: true, userId: data.user?.id ?? null }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
