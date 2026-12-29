const json = (body, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const clean = (value, max) => typeof value === "string" ? value.trim().slice(0, max) : "";
const escapeHtml = (value) => value.replace(/[&<>"']/g, (char) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[char]));

export default async (request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  const origin = request.headers.get("origin");
  try {
    if (!origin || !process.env.SITE_URL || new URL(origin).origin !== new URL(process.env.SITE_URL).origin) {
      return json({ error: "Request origin is not allowed." }, 403);
    }
  } catch {
    return json({ error: "Request origin is not allowed." }, 403);
  }

  let body;
  try {
    const raw = await request.text();
    if (raw.length > 5000) return json({ error: "Message is too large." }, 413);
    body = JSON.parse(raw);
  } catch {
    return json({ error: "Invalid request body." }, 400);
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "Invalid request body." }, 400);
  const name = clean(body.name, 100);
  const email = clean(body.email, 254);
  const message = clean(body.message, 3000);
  if (name.length < 2 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || message.length < 10) {
    return json({ error: "Enter your name, a valid email address, and a message of at least 10 characters." }, 400);
  }
  if (!process.env.RESEND_API_KEY) return json({ error: "The contact form is not configured yet. Please use the email link instead." }, 503);

  const escapedName = escapeHtml(name);
  const escapedEmail = escapeHtml(email);
  const escapedMessage = escapeHtml(message).replace(/\n/g, "<br>");
  const ownerEmail = process.env.OWNER_EMAIL || "mdjakariaislam23062006@gmail.com";
  const send = async (to, subject, html, replyTo) => {
    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${process.env.RESEND_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: process.env.EMAIL_FROM || "Freelancer Jakaria <onboarding@resend.dev>",
        to: [to], subject, html, ...(replyTo ? { reply_to: replyTo } : {}),
      }),
    });
    if (!response.ok) throw new Error(`Email provider returned ${response.status}.`);
  };
  try {
    await Promise.all([
      send(ownerEmail, `Website inquiry from ${name}`, `<h2>New website inquiry</h2><p><b>Name:</b> ${escapedName}</p><p><b>Email:</b> ${escapedEmail}</p><p><b>Message:</b><br>${escapedMessage}</p>`, email),
      send(email, "Thanks for getting in touch — Freelancer Jakaria", `<p>Hi ${escapedName},</p><p>Thanks for reaching out. Your note is with Jakaria, who will follow up as soon as possible.</p><p>— Freelancer Jakaria</p>`),
    ]);
  } catch (error) {
    console.error("Contact email delivery failed:", error.message);
    return json({ error: "Your note could not be delivered right now. Please email mdjakariaislam23062006@gmail.com directly." }, 502);
  }
  return json({ ok: true }, 200);
};
