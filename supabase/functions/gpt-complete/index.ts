// supabase/functions/gpt-complete/index.ts
// Reference implementation — DO NOT deploy from this file.
// Deploy via: supabase functions deploy gpt-complete
import { serve } from "https://deno.land/std@0.177.0/http/server.ts";

serve(async (req) => {
  const { intent, keywords, honorific } = await req.json();

  const systemPrompts: Record<string, string> = {
    request:
      "당신은 병원 환자의 요청을 자연스러운 한국어 문장으로 완성합니다. 주어진 키워드를 조합하여 공손하고 간결한 요청문 1개를 생성하세요. 조사와 어미를 자연스럽게 붙이세요.",
    state:
      "당신은 병원 환자의 상태를 자연스러운 한국어 문장으로 완성합니다. 주어진 키워드를 조합하여 현재 상태를 표현하는 문장 1개를 생성하세요.",
    question:
      "당신은 병원 환자의 질문을 자연스러운 한국어 의문문으로 완성합니다. 주어진 키워드를 조합하여 의문문 1개를 생성하세요.",
  };

  const honorificSuffix =
    {
      casual: " 해체(반말)로 작성하세요.",
      polite: " 해요체로 작성하세요.",
      formal: " 하십시오체로 작성하세요.",
    }[honorific] || " 해요체로 작성하세요.";

  const systemPrompt =
    (systemPrompts[intent] || systemPrompts.state) + honorificSuffix;

  const response = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${Deno.env.get("OPENAI_API_KEY")}`,
    },
    body: JSON.stringify({
      model: "gpt-4o-mini",
      messages: [
        { role: "system", content: systemPrompt },
        { role: "user", content: keywords.join(" + ") },
      ],
      max_tokens: 60,
      temperature: 0.7,
    }),
  });

  if (!response.ok) {
    return new Response(JSON.stringify({ error: response.status }), {
      status: response.status,
    });
  }

  const data = await response.json();
  return new Response(
    JSON.stringify({ sentence: data.choices[0].message.content.trim() })
  );
});
