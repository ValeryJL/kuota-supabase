// ISO/IEC 27701 Data Portability Endpoint: exports all user-owned data as JSON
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
      return new Response(JSON.stringify({ error: 'Missing Authorization header' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } },
    );

    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const [
      profile,
      paymentMethods,
      workMonths,
      workEntries,
      expensePlans,
      expenseInstallments,
      monthlyBalances,
      paymentAllocations,
    ] = await Promise.all([
      supabase.from('profiles').select('*').single(),
      supabase.from('payment_methods').select('*'),
      supabase.from('work_months').select('*'),
      supabase.from('work_entries').select('*'),
      supabase.from('expense_plans').select('*'),
      supabase.from('expense_installments').select('*'),
      supabase.from('monthly_balances').select('*'),
      supabase.from('payment_allocations').select('*'),
    ]);

    const payload = {
      exported_at: new Date().toISOString(),
      user_id: user.id,
      email: user.email,
      profile: profile.data,
      payment_methods: paymentMethods.data ?? [],
      work_months: workMonths.data ?? [],
      work_entries: workEntries.data ?? [],
      expense_plans: expensePlans.data ?? [],
      expense_installments: expenseInstallments.data ?? [],
      monthly_balances: monthlyBalances.data ?? [],
      payment_allocations: paymentAllocations.data ?? [],
    };

    return new Response(JSON.stringify(payload, null, 2), {
      status: 200,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json',
        'Content-Disposition': `attachment; filename="gastos-export-${user.id}.json"`,
      },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
