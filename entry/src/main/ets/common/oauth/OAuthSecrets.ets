/**
 * OAuth public-client configuration.
 *
 * These are NOT client secrets. OAuth 2.0 for native apps uses PKCE, so the
 * application is a public client and no secret is embedded in the bundle.
 *
 * The Microsoft Entra client ID is an application identifier, not a secret.
 * Setup instructions: docs/OAUTH_SETUP.md
 */

/** Microsoft Entra -> App registrations -> Application (client) ID. */
export const MICROSOFT_CLIENT_ID: string = '432cb8e9-7faf-4089-a1f9-896c158b99eb';
