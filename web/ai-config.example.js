// The Firebase project Beacon uses only for AI: a project with NO billing account, so the cloud model
// (Gemini Developer API, free tier, through Firebase AI Logic) can never cost money.
// Copy this file to ai-config.js and paste that project's web app config (Firebase console >
// Project settings > Your apps > Web app). ai-config.js is git-ignored and is uploaded with the site.
// Without it Beacon still runs: every AI feature answers with its plain rules.
export const aiConfig = {
  apiKey: "",
  authDomain: "",
  projectId: "",
  appId: "",
  // App Check for the hosted site: the AI project's reCAPTCHA Enterprise SITE key (the public half).
  // On localhost the debug token comes from firebase-config.js (appCheckDebugToken), registered in both projects.
  recaptchaSiteKey: "",
};
