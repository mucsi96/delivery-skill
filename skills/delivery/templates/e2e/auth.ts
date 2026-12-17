// Node only: gets a real access token from the mock OIDC provider, so the API
// verifies a genuine JWT signature, issuer, audience and expiry.
const ISSUER = process.env.TEST_OAUTH2_URL ?? 'http://localhost:8050';
const CLIENT_ID = 'test-client';
const REDIRECT_URI = 'http://localhost/test';

export async function getAccessToken(): Promise<string> {
  const authorize = new URL(`${ISSUER}/default/authorize`);
  authorize.search = new URLSearchParams({ client_id: CLIENT_ID, redirect_uri: REDIRECT_URI, response_type: 'code' }).toString();
  const authorization = await fetch(authorize, { redirect: 'manual' });
  const location = authorization.headers.get('location');
  if (!location) throw new Error(`Mock authorize request failed: ${authorization.status}`);
  const code = new URL(location).searchParams.get('code');
  if (!code) throw new Error(`Mock authorize response has no code: ${location}`);

  const tokens = await fetch(`${ISSUER}/default/token`, {
    method: 'POST',
    body: new URLSearchParams({ grant_type: 'authorization_code', client_id: CLIENT_ID, redirect_uri: REDIRECT_URI, code }),
  });
  if (!tokens.ok) throw new Error(`Mock token request failed: ${tokens.status}`);
  return (await tokens.json()).access_token;
}

export async function apiHeaders(): Promise<Record<string, string>> {
  return { Authorization: `Bearer ${await getAccessToken()}` };
}
