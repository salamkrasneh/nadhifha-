// Supabase Edge Function: analyze-photo
// تحلل الصورة عبر OpenAI Vision وتعيد النتيجة وتحفظها في جدول cleanup_photos
// النشر: supabase functions deploy analyze-photo
// السر المطلوب: supabase secrets set OPENAI_API_KEY=sk-...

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
      return new Response(JSON.stringify({ error: 'يجب تسجيل الدخول.' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const openAiKey = Deno.env.get('OPENAI_API_KEY');

    const userClient = createClient(supabaseUrl, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'جلسة غير صالحة.' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { photoId, publicUrl } = await req.json();
    if (!photoId || !publicUrl) {
      return new Response(JSON.stringify({ error: 'بيانات الصورة ناقصة.' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (!openAiKey) {
      return new Response(
        JSON.stringify({
          error: 'خدمة تحليل الصور غير مفعّلة على الخادم (OPENAI_API_KEY مفقود).',
        }),
        { status: 503, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const aiResp = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${openAiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model: 'gpt-4o-mini',
        response_format: { type: 'json_object' },
        messages: [
          {
            role: 'system',
            content:
              'You classify outdoor cleanup photos. Reply ONLY with JSON: {"status":"dirty"|"clean"|"uncertain","confidence":0.0..1.0,"explanation":"short Arabic explanation"}. Do not report percentages.',
          },
          {
            role: 'user',
            content: [
              {
                type: 'text',
                text: 'هل توجد نفايات أو قمامة واضحة في هذا المكان أم يبدو نظيفاً؟ أجب بالعربية باختصار.',
              },
              { type: 'image_url', image_url: { url: publicUrl } },
            ],
          },
        ],
        max_tokens: 160,
      }),
    });

    if (!aiResp.ok) {
      const errText = await aiResp.text();
      return new Response(
        JSON.stringify({ error: 'تعذّر تحليل الصورة عبر خدمة الذكاء الاصطناعي.', detail: errText }),
        { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const aiJson = await aiResp.json();
    const rawContent = aiJson.choices?.[0]?.message?.content ?? '{}';
    const parsed = JSON.parse(rawContent);
    const status = ['dirty', 'clean', 'uncertain'].includes(parsed.status)
      ? parsed.status
      : 'uncertain';
    const analysis = {
      status,
      confidence: Number(parsed.confidence ?? 0),
      explanation: String(parsed.explanation ?? ''),
      method: 'vision_presence',
    };

    const adminClient = createClient(supabaseUrl, serviceKey);
    const { error: updateErr } = await adminClient
      .from('cleanup_photos')
      .update({ analysis })
      .eq('id', photoId)
      .eq('owner_id', user.id);

    if (updateErr) {
      return new Response(JSON.stringify({ error: updateErr.message }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ photoId, publicUrl, analysis }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
