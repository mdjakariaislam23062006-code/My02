import { createClient } from "@supabase/supabase-js";

const json = (body, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const clean = (value, max) => typeof value === "string" ? value.trim().slice(0, max) : "";
const escapeHtml = (value) => value.replace(/[&<>"']/g, (char) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[char]));
const allowedServices = new Set([
  "Search engine optimization", "Social media marketing", "Search engine marketing",
  "Google Ads management", "Meta Ads management", "Content strategy",
  "Website design & development", "Digital marketing strategy",
  "Business growth consulting", "Other",
]);

function isAllowedOrigin(request) {
  const origin = request.headers.get("origin");
  const configured = process.env.SITE_URL;
  if (!origin || !configured) return false;
  try {
    return new URL(origin).origin === new URL(configured).origin;
  } catch {
    return false;
  }
}

async function sendEmail({ to, subject, html, replyTo }) {
  const apiKey = process.env.RESEND_API_KEY;
  if (!apiKey) throw new Error("Email provider is not configured.");
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from: process.env.EMAIL_FROM || "Freelancer Jakaria <onboarding@resend.dev>",
      to: [to],
      subject,
      html,
      ...(replyTo ? { reply_to: replyTo } : {}),
    }),
  });
  if (!response.ok) throw new Error(`Email provider returned ${response.status}.`);
}

export default async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204 });
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  if (!isAllowedOrigin(request)) return json({ error: "Request origin is not allowed." }, 403);

  const authorization = request.headers.get("authorization") ?? "";
  const token = authorization.match(/^Bearer ([\w.-]+)$/)?.[1];
  if (!token) return json({ error: "Sign in before submitting a work order." }, 401);

  let input;
  try {
    const raw = await request.text();
    if (raw.length > 15000) return json({ error: "Request is too large." }, 413);
    input = JSON.parse(raw);
  } catch {
    return json({ error: "Invalid request body." }, 400);
  }
  if (!input || typeof input !== "object" || Array.isArray(input)) return json({ error: "Invalid request body." }, 400);

  const order = {
    business_name: clean(input.business_name, 160),
    service: clean(input.service, 100),
    description: clean(input.description, 5000),
    budget: clean(input.budget, 60),
    expected_delivery: clean(input.expected_delivery, 100),
    reference_url: clean(input.reference_url, 500),
    requirements: clean(input.requirements, 3000),
    whatsapp: clean(input.whatsapp, 30),
  };
  if (order.business_name.length < 2 || order.description.length < 20 || !allowedServices.has(order.service)) {
    return json({ error: "Add a business name, choose a service, and describe the project in at least 20 characters." }, 400);
  }
  if (order.reference_url) {
    try {
      if (!["http:", "https:"].includes(new URL(order.reference_url).protocol)) throw new Error();
    } catch {
      return json({ error: "Reference website must be a valid http or https URL." }, 400);
    }
  }

  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const anonKey = process.env.SUPABASE_ANON_KEY || process.env.VITE_SUPABASE_ANON_KEY;
  if (!url || !anonKey) return json({ error: "Work orders are not configured yet." }, 503);
  const client = createClient(url, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } });
  const { data: userResult, error: authError } = await client.auth.getUser(token);
  if (authError || !userResult.user?.email_confirmed_at) return json({ error: "Verify your email address and sign in again before submitting." }, 401);
  const user = userResult.user;
  const { data: clientProfile, error: clientError } = await client.from("clients").select("id").eq("user_id", user.id).single();
  if (clientError || !clientProfile) return json({ error: "Your client profile is not ready. Contact the site owner for help." }, 409);

  const { data: savedOrder, error: saveError } = await client.from("orders").insert({ ...order, client_id: clientProfile.id }).select("id, order_number, created_at").single();
  if (saveError) {
    console.error("Could not save work order:", saveError.message);
    return json({ error: "Your work order could not be saved. Please try again or email the site owner." }, 500);
  }

  const ownerEmail = process.env.OWNER_EMAIL || "mdjakariaislam23062006@gmail.com";
  const safe = Object.fromEntries(Object.entries(order).map(([key, value]) => [key, escapeHtml(value || "Not provided")]));
  const createdAt = new Date(savedOrder.created_at).toLocaleString("en-US", { timeZone: "UTC", timeZoneName: "short" });
  const clientName = escapeHtml(clean(user.user_metadata?.full_name, 100) || "Client");
  const clientEmail = escapeHtml(clean(user.email, 254));
  const emailBody = `<h2>New Freelancer Jakaria work order</h2><p><b>Order ID:</b> ${escapeHtml(savedOrder.order_number)}</p><p><b>Client:</b> ${clientName}</p><p><b>Client email:</b> ${clientEmail}</p><p><b>Service:</b> ${safe.service}</p><p><b>Business:</b> ${safe.business_name}</p><p><b>Budget:</b> ${safe.budget}</p><p><b>Expected delivery:</b> ${safe.expected_delivery}</p><p><b>Description:</b><br>${safe.description.replace(/\n/g, "<br>")}</p><p><b>Additional requirements:</b><br>${safe.requirements.replace(/\n/g, "<br>")}</p><p><b>Reference:</b> ${safe.reference_url}</p><p><b>WhatsApp:</b> ${safe.whatsapp}</p><p><b>Submitted:</b> ${escapeHtml(createdAt)}</p>`;

  try {
    await Promise.all([
      sendEmail({ to: ownerEmail, subject: `New work order ${savedOrder.order_number}`, html: emailBody, replyTo: user.email }),
      sendEmail({ to: user.email, subject: `We received your request ${savedOrder.order_number}`, html: `<p>Hi ${clientName},</p><p>Your project request is safely in the Freelancer Jakaria workspace.</p><p><b>Order ID:</b> ${escapeHtml(savedOrder.order_number)}</p><p>Jakaria will review the details and follow up. You can track updates in your client dashboard.</p><p>— Freelancer Jakaria</p>` }),
    ]);
  } catch (error) {
    console.error("Order email notification failed:", error.message);
    return json({ orderId: savedOrder.order_number, orderUuid: savedOrder.id, emailWarning: "Your request is saved, but an email notification could not be sent. It is available in the private owner dashboard." }, 201);
  }
  return json({ orderId: savedOrder.order_number, orderUuid: savedOrder.id }, 201);
};
