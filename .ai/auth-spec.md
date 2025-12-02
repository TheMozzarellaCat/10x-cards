# Authentication System Technical Specification - 10xCards

## 1. Overview

This document describes the technical architecture for implementing user authentication functionality in the 10xCards application. The implementation is based on requirements from the PRD, specifically:
- **Top-level US-003**: Rule Collections (lines 3-12)
- **Top-level US-004**: Secure Access and Authentication (lines 14-27)
- **Detailed User Stories**: US-001 (Registration), US-002 (Login), US-009 (Secure Access) from lines 78-150

**Note**: The PRD contains overlapping user story numbering. This spec follows the top-level requirements (lines 3-27) which take precedence.

### 1.1 Goals

- Implement secure user registration, login, logout, and password recovery
- Integrate Supabase Auth with Astro's server-side rendering architecture
- Maintain backward compatibility with existing "ad-hoc" generation functionality
- Prepare the foundation for future Rule Collections feature (US-003)

### 1.2 Key Constraints

- No external authentication providers (Google, GitHub, etc.)
- Users CAN use flashcard generation without logging in (existing behavior)
- Users CANNOT access Rule Collections without logging in
- Must work with existing Node.js standalone adapter configuration

---

## 2. User Interface Architecture

### 2.1 New Pages

#### 2.1.1 Login Page (`src/pages/auth/login.astro`)

**Purpose:** Dedicated page for user authentication.

**Components:**
- `LoginForm` (React component with `client:load`)
  - Email input field
  - Password input field
  - "Forgot Password?" link
  - Submit button
  - Link to registration page

**Validation Cases:**
| Field | Validation | Error Message |
|-------|------------|---------------|
| Email | Required | "Email is required" |
| Email | Valid format | "Please enter a valid email address" |
| Password | Required | "Password is required" |
| Password | Min 8 characters | "Password must be at least 8 characters" |

**Error Handling:**
- Invalid credentials: "Invalid email or password"
- Account not verified: "Please verify your email before logging in"
- Rate limiting: "Too many login attempts. Please try again later"
- Network error: "Unable to connect. Please check your connection"

**Success Flow:**
1. User submits valid credentials
2. Supabase Auth validates and returns session
3. Middleware stores session in cookie
4. User is redirected to `/generate` (or previous intended destination)

---

#### 2.1.2 Registration Page (`src/pages/auth/register.astro`)

**Purpose:** Dedicated page for new user account creation.

**Components:**
- `RegisterForm` (React component with `client:load`)
  - Email input field
  - Password input field
  - Confirm Password input field
  - Submit button
  - Link to login page

**Validation Cases:**
| Field | Validation | Error Message |
|-------|------------|---------------|
| Email | Required | "Email is required" |
| Email | Valid format | "Please enter a valid email address" |
| Email | Not already registered | "An account with this email already exists" |
| Password | Required | "Password is required" |
| Password | Min 8 characters | "Password must be at least 8 characters" |
| Password | Contains uppercase | "Password must contain at least one uppercase letter" |
| Password | Contains number | "Password must contain at least one number" |
| Confirm Password | Matches password | "Passwords do not match" |

**Error Handling:**
- Email already exists: "An account with this email already exists"
- Weak password: Supabase policy message
- Network error: "Unable to connect. Please check your connection"

**Success Flow:**
1. User submits valid registration data
2. Supabase creates user account
3. User is automatically logged in (session created)
4. Confirmation email sent for email verification (optional, based on Supabase config)
5. User redirected to `/generate` page with success message

**Note**: Per PRD US-001 (line 84), user should be automatically logged in after successful registration, not redirected to login page.

---

#### 2.1.3 Password Recovery Page (`src/pages/auth/forgot-password.astro`)

**Purpose:** Initiate password reset process.

**Components:**
- `ForgotPasswordForm` (React component with `client:load`)
  - Email input field
  - Submit button
  - Link back to login

**Validation Cases:**
| Field | Validation | Error Message |
|-------|------------|---------------|
| Email | Required | "Email is required" |
| Email | Valid format | "Please enter a valid email address" |

**Success Flow:**
1. User submits email
2. Supabase sends password reset email (if account exists)
3. User sees success message (always show success to prevent email enumeration)

---

#### 2.1.4 Reset Password Page (`src/pages/auth/reset-password.astro`)

**Purpose:** Set new password after clicking reset link from email.

**Components:**
- `ResetPasswordForm` (React component with `client:load`)
  - New Password input field
  - Confirm New Password input field
  - Submit button

**Validation Cases:**
| Field | Validation | Error Message |
|-------|------------|---------------|
| Password | Required | "Password is required" |
| Password | Min 8 characters | "Password must be at least 8 characters" |
| Password | Contains uppercase | "Password must contain at least one uppercase letter" |
| Password | Contains number | "Password must contain at least one number" |
| Confirm Password | Matches password | "Passwords do not match" |

**Query Parameters:**
- Receives token from Supabase via URL hash (handled by Supabase client library)

**Success Flow:**
1. User arrives from email link with reset token
2. User enters new password
3. Supabase validates token and updates password
4. User redirected to login with success message

---

### 2.2 Layout Modifications

#### 2.2.1 Updated Layout (`src/layouts/Layout.astro`)

**Changes Required:**
- Add header/navbar component with authentication controls
- Conditionally render login/register buttons OR user menu based on auth state

**New Components:**

##### `Header.astro` (Static Astro component)
```
- Logo/App name (links to home)
- Navigation (if needed)
- Auth controls slot (for React component)
```

##### `AuthControls` (React component with `client:load`)
```
When NOT authenticated:
- "Login" button → navigates to /auth/login
- "Register" button → navigates to /auth/register

When authenticated:
- User email/avatar display
- Dropdown menu with:
  - "My Flashcards" link → /flashcards (PRD requirement)
  - "My Collections" link → /collections (for future US-003)
  - "Account Settings" link → /account (for account deletion)
  - "Logout" button
```

**Props passed from Astro to React:**
- `isAuthenticated: boolean`
- `userEmail: string | null`

---

### 2.3 Existing Page Modifications

#### 2.3.1 Generate Page (`src/pages/generate.astro`)

**Current Behavior:** Accessible without authentication, uses `DEFAULT_USER_ID`.

**New Behavior:**
- Remains accessible without authentication (PRD US-004 line 22)
- When authenticated: uses actual user ID
- When not authenticated: continues using `DEFAULT_USER_ID` (anonymous mode)
- Add visual indicator showing auth state (e.g., "Generating as Guest" vs user email)

**Component Updates:**
- `FlashcardGenerationView`: No changes required (user ID handled server-side)

---

### 2.4 New Pages Required

#### 2.4.1 My Flashcards Page (`src/pages/flashcards.astro`)

**Purpose:** List, edit, and delete user's flashcards (PRD US-005, US-006, US-007).

**Access Control:** Requires authentication (redirect to `/auth/login` if not authenticated)

**Components:**
- `FlashcardListView` (React component with `client:load`)
  - List of all user's flashcards (both manual and AI-generated)
  - Edit button for each flashcard
  - Delete button with confirmation modal
  - "Add New Flashcard" button
  - Filter/sort options (by source, date, etc.)

**Features:**
- Display flashcard front, back, source, and creation date
- Inline editing or modal-based editing
- Delete with confirmation dialog
- Manual flashcard creation form
- Pagination for large lists

---

#### 2.4.2 Account Settings Page (`src/pages/account.astro`)

**Purpose:** Manage account settings and deletion (PRD line 49).

**Access Control:** Requires authentication

**Components:**
- `AccountSettings` (React component with `client:load`)
  - Display user email
  - Change password section
  - Danger zone: Delete account button with confirmation

**Features:**
- Password change functionality
- Account deletion with multi-step confirmation
- Display account statistics (total flashcards, generations, etc.)

---

#### 2.4.3 Learning Session Page (`src/pages/learn.astro`)

**Purpose:** Spaced repetition learning session (PRD US-008).

**Access Control:** Requires authentication (flashcards are user-specific)

**Components:**
- `LearningSession` (React component with `client:load`)
  - Display flashcard front
  - Reveal button to show back
  - Rating buttons (based on spaced repetition algorithm)
  - Progress indicator
  - Session completion summary

**Note:** This page requires spaced repetition algorithm integration (external library) and additional database schema for tracking review schedules.

---

### 2.5 New Shared Components

#### 2.5.1 Form Components (`src/components/auth/`)

| Component | Type | Purpose |
|-----------|------|---------|
| `AuthFormWrapper.tsx` | React | Shared form layout with title, description, links |
| `EmailInput.tsx` | React | Reusable email input with validation |
| `PasswordInput.tsx` | React | Password input with show/hide toggle |
| `AuthButton.tsx` | React | Submit button with loading state |
| `AuthError.tsx` | React | Error message display component |

#### 2.5.2 UI Components (Shadcn/ui extensions)

| Component | Source | Purpose |
|-----------|--------|---------|
| `Input` | Shadcn/ui | Add to `src/components/ui/input.tsx` |
| `Card` | Shadcn/ui | Add to `src/components/ui/card.tsx` |
| `DropdownMenu` | Shadcn/ui | For user menu in header |
| `Avatar` | Shadcn/ui | For user display in header |

---

## 3. Backend Logic

### 3.1 API Endpoints

#### 3.1.1 Authentication Endpoints (`src/pages/api/auth/`)

##### POST `/api/auth/register`

**Purpose:** Create new user account.

**Request Body (Zod Schema):**
```typescript
const registerSchema = z.object({
  email: z.string().email("Invalid email format"),
  password: z.string()
    .min(8, "Password must be at least 8 characters")
    .regex(/[A-Z]/, "Password must contain at least one uppercase letter")
    .regex(/[0-9]/, "Password must contain at least one number"),
});
```

**Response:**
- `201 Created`: `{ user: { id: string, email: string }, message: "Registration successful" }`
- `400 Bad Request`: `{ error: string, details?: ZodError }`
- `409 Conflict`: `{ error: "Email already registered" }`
- `500 Internal Server Error`: `{ error: "Registration failed" }`

**Side Effects:**
- Creates user account in Supabase Auth
- Automatically logs user in (creates session)
- Sets HTTP-only session cookie via Supabase
- Sends email verification (if enabled in Supabase config)

---

##### POST `/api/auth/login`

**Purpose:** Authenticate user and create session.

**Request Body (Zod Schema):**
```typescript
const loginSchema = z.object({
  email: z.string().email("Invalid email format"),
  password: z.string().min(1, "Password is required"),
});
```

**Response:**
- `200 OK`: `{ user: { id: string, email: string } }`
- `400 Bad Request`: `{ error: string, details?: ZodError }`
- `401 Unauthorized`: `{ error: "Invalid credentials" }`
- `500 Internal Server Error`: `{ error: "Login failed" }`

**Side Effects:**
- Sets HTTP-only session cookie via Supabase

---

##### POST `/api/auth/logout`

**Purpose:** End user session.

**Request Body:** None required

**Response:**
- `200 OK`: `{ message: "Logged out successfully" }`
- `500 Internal Server Error`: `{ error: "Logout failed" }`

**Side Effects:**
- Clears session cookie via Supabase

---

##### POST `/api/auth/forgot-password`

**Purpose:** Initiate password reset flow.

**Request Body (Zod Schema):**
```typescript
const forgotPasswordSchema = z.object({
  email: z.string().email("Invalid email format"),
});
```

**Response:**
- `200 OK`: `{ message: "If an account exists, a reset email has been sent" }`
- `400 Bad Request`: `{ error: string, details?: ZodError }`
- `500 Internal Server Error`: `{ error: "Request failed" }`

**Note:** Always returns success to prevent email enumeration attacks.

---

##### POST `/api/auth/reset-password`

**Purpose:** Complete password reset with new password.

**Request Body (Zod Schema):**
```typescript
const resetPasswordSchema = z.object({
  password: z.string()
    .min(8, "Password must be at least 8 characters")
    .regex(/[A-Z]/, "Password must contain at least one uppercase letter")
    .regex(/[0-9]/, "Password must contain at least one number"),
});
```

**Note:** Reset token is handled via Supabase client-side session recovery.

**Response:**
- `200 OK`: `{ message: "Password reset successful" }`
- `400 Bad Request`: `{ error: string, details?: ZodError }`
- `401 Unauthorized`: `{ error: "Invalid or expired reset token" }`
- `500 Internal Server Error`: `{ error: "Password reset failed" }`

---

##### GET `/api/auth/session`

**Purpose:** Check current authentication state.

**Response:**
- `200 OK`: `{ user: { id: string, email: string } | null, isAuthenticated: boolean }`

---

##### DELETE `/api/auth/account`

**Purpose:** Delete user account and all associated data (PRD requirement line 49).

**Request Body:** None required (authenticated user from session)

**Response:**
- `200 OK`: `{ message: "Account deleted successfully" }`
- `401 Unauthorized`: `{ error: "Authentication required" }`
- `500 Internal Server Error`: `{ error: "Account deletion failed" }`

**Side Effects:**
- Deletes user account from Supabase Auth
- Cascades deletion to all user's flashcards (via database foreign key constraints)
- Cascades deletion to all user's generations (via database foreign key constraints)
- Clears session cookie

**Implementation Notes:**
- Requires database foreign key constraints with `ON DELETE CASCADE` for `flashcards.user_id` and `generations.user_id`
- Should be implemented as a transaction to ensure data consistency
- Consider soft delete vs hard delete based on GDPR requirements

---

### 3.2 Existing Endpoint Modifications

#### 3.2.1 POST `/api/flashcards` Modifications

**Current:** Uses hardcoded `DEFAULT_USER_ID`.

**New Logic:**
```typescript
const userId = locals.user?.id ?? DEFAULT_USER_ID;
```

**Behavior:**
- Authenticated users: flashcards linked to their account
- Anonymous users: flashcards linked to DEFAULT_USER_ID (guest data)

---

#### 3.2.2 POST `/api/generations` Modifications

**Current:** Uses hardcoded `DEFAULT_USER_ID` in `GenerationService`.

**New Logic:**
- Pass `userId` from API route to `GenerationService`
- Service uses provided userId instead of constant

**Changes Required:**
1. Update `GenerationService.generateFlashcards()` signature to accept `userId`
2. Update API route to pass `locals.user?.id ?? DEFAULT_USER_ID`

---

### 3.3 Services Layer

#### 3.3.1 New Auth Service (`src/lib/auth.service.ts`)

**Purpose:** Encapsulate Supabase Auth operations for cleaner API routes.

**Interface:**
```typescript
export class AuthService {
  constructor(private readonly supabase: SupabaseClient);

  async register(email: string, password: string): Promise<AuthResult>;
  async login(email: string, password: string): Promise<AuthResult>;
  async logout(): Promise<void>;
  async forgotPassword(email: string): Promise<void>;
  async resetPassword(password: string): Promise<void>;
  async changePassword(currentPassword: string, newPassword: string): Promise<void>;
  async deleteAccount(userId: string): Promise<void>;
  async getSession(): Promise<Session | null>;
  async getUser(): Promise<User | null>;
}

type AuthResult = {
  user: { id: string; email: string } | null;
  error: AuthError | null;
};
```

**Additional Methods:**
- `changePassword()`: For account settings page
- `deleteAccount()`: For GDPR compliance and PRD requirement (line 49)

---

### 3.4 Data Models

#### 3.4.1 Type Definitions (`src/types.ts` additions)

```typescript
// ------------------------------------------------------------------------------------------------
// Auth DTOs
// ------------------------------------------------------------------------------------------------

export interface RegisterDto {
  email: string;
  password: string;
}

export interface LoginDto {
  email: string;
  password: string;
}

export interface ForgotPasswordDto {
  email: string;
}

export interface ResetPasswordDto {
  password: string;
}

export interface AuthUserDto {
  id: string;
  email: string;
}

export interface SessionResponseDto {
  user: AuthUserDto | null;
  isAuthenticated: boolean;
}

export interface AuthResponseDto {
  user?: AuthUserDto;
  message?: string;
  error?: string;
  details?: unknown;
}

export interface ChangePasswordDto {
  currentPassword: string;
  newPassword: string;
}

export interface DeleteAccountConfirmationDto {
  email: string;
  confirmation: string; // User must type "DELETE" to confirm
}
```

---

## 4. Authentication System

### 4.1 Supabase Auth Configuration

#### 4.1.1 Supabase Client Updates (`src/db/supabase.client.ts`)

**Current Implementation:**
```typescript
export const supabaseClient = createClient<Database>(supabaseUrl, supabaseAnonKey);
```

**New Implementation:**
Create two client instances:
1. **Server Client** - For SSR routes with cookie-based auth
2. **Browser Client** - For client-side React components

```typescript
// Server-side client factory (for use in middleware/API routes)
export function createServerSupabaseClient(cookies: AstroCookies) {
  return createServerClient<Database>(supabaseUrl, supabaseAnonKey, {
    cookies: {
      get: (key) => cookies.get(key)?.value,
      set: (key, value, options) => cookies.set(key, value, options),
      remove: (key, options) => cookies.delete(key, options),
    },
  });
}

// Browser client (for React components)
export const supabaseBrowserClient = createBrowserClient<Database>(
  supabaseUrl,
  supabaseAnonKey
);
```

**Dependencies:**
- Add `@supabase/ssr` package for SSR-compatible client

---

### 4.2 Middleware Updates (`src/middleware/index.ts`)

**Current Implementation:**
```typescript
export const onRequest = defineMiddleware((context, next) => {
  context.locals.supabase = supabaseClient;
  return next();
});
```

**New Implementation:**
```typescript
import { defineMiddleware, sequence } from "astro:middleware";
import { createServerSupabaseClient } from "../db/supabase.client";

const authMiddleware = defineMiddleware(async (context, next) => {
  // Create server-side Supabase client with cookie handling
  const supabase = createServerSupabaseClient(context.cookies);
  context.locals.supabase = supabase;

  // Get current session
  const { data: { session }, error } = await supabase.auth.getSession();
  
  // Set user in locals for access in routes
  context.locals.user = session?.user ?? null;
  context.locals.session = session;

  return next();
});

// Route protection middleware
const protectedRoutesMiddleware = defineMiddleware(async (context, next) => {
  const protectedPaths = [
    '/collections',  // Future US-003 feature
    '/flashcards',   // My Flashcards page (PRD US-005, US-006, US-007)
    '/learn',        // Learning session (PRD US-008)
    '/account',      // Account settings
  ];
  const isProtectedRoute = protectedPaths.some(path => 
    context.url.pathname.startsWith(path)
  );

  if (isProtectedRoute && !context.locals.user) {
    return context.redirect('/auth/login?redirect=' + encodeURIComponent(context.url.pathname));
  }

  return next();
});

export const onRequest = sequence(authMiddleware, protectedRoutesMiddleware);
```

---

### 4.3 Environment Types Update (`src/env.d.ts`)

**Updated Locals Interface:**
```typescript
import type { SupabaseClient, Session, User } from "@supabase/supabase-js";
import type { Database } from "./db/database.types";

declare global {
  namespace App {
    interface Locals {
      supabase: SupabaseClient<Database>;
      user: User | null;
      session: Session | null;
    }
  }
}
```

---

### 4.4 Session Management

#### 4.4.1 Cookie Configuration

Supabase SSR library handles cookie management automatically. Configuration:

| Setting | Value | Purpose |
|---------|-------|---------|
| Cookie Name | `sb-<project>-auth-token` | Supabase default |
| HttpOnly | `true` | Prevent XSS attacks |
| Secure | `true` (production) | HTTPS only |
| SameSite | `Lax` | CSRF protection |
| Path | `/` | Available site-wide |
| Max-Age | Session-based | Based on Supabase settings |

---

### 4.5 Authentication Flow Diagrams

#### 4.5.1 Login Flow

```
User                 Browser              API Route            Supabase Auth
  |                     |                     |                     |
  |--[Enter creds]----->|                     |                     |
  |                     |--[POST /login]----->|                     |
  |                     |                     |--[signInWithPassword]->|
  |                     |                     |<----[Session]-------|
  |                     |                     |--[Set cookie]       |
  |                     |<---[200 + cookie]---|                     |
  |<--[Redirect /generate]|                   |                     |
```

#### 4.5.2 Session Validation (SSR)

```
Browser              Middleware           Supabase Auth
   |                     |                     |
   |--[Request + cookie]->|                    |
   |                     |--[getSession()]---->|
   |                     |<---[Session/null]---|
   |                     |--[Set locals.user]  |
   |                     |--[next()]           |
```

#### 4.5.3 Password Reset Flow

```
User                 Browser              API Route            Supabase Auth         Email
  |                     |                     |                     |                  |
  |--[Enter email]----->|                     |                     |                  |
  |                     |--[POST /forgot-password]->|               |                  |
  |                     |                     |--[resetPasswordForEmail]->|            |
  |                     |                     |                     |--[Send email]--->|
  |                     |<---[200]------------|                     |                  |
  |<--[Show success]----|                     |                     |                  |
  |                     |                     |                     |                  |
  |<---[Click link in email]--------------------------------------------------|        |
  |                     |                     |                     |                  |
  |--[/reset-password?token=...]->|           |                     |                  |
  |                     |--[Exchange token]-->|--[verifyOtp]------->|                  |
  |                     |                     |<---[Session]--------|                  |
  |--[Enter new password]->|                  |                     |                  |
  |                     |--[POST /reset-password]->|                |                  |
  |                     |                     |--[updateUser]------>|                  |
  |                     |<---[200]------------|                     |                  |
  |<--[Redirect /login]--|                    |                     |                  |
```

---

## 5. Security Considerations

### 5.1 Input Validation

- All inputs validated server-side using Zod schemas
- Client-side validation for UX, never trusted
- Email format validation on both sides
- Password strength requirements enforced

### 5.2 Rate Limiting

- Supabase provides built-in rate limiting for auth endpoints
- Consider adding application-level rate limiting for `/api/auth/*` routes
- Recommended: 5 login attempts per 15 minutes per IP

### 5.3 Error Handling

- Never expose internal error details to client
- Generic error messages for auth failures (prevent enumeration)
- Log detailed errors server-side for debugging

### 5.4 Token Security

- Session tokens stored in HTTP-only cookies
- Password reset tokens expire after 1 hour (Supabase default)
- Refresh tokens rotated automatically by Supabase

---

## 6. Migration Strategy

### 6.1 Phase 1: Infrastructure

1. Install `@supabase/ssr` package
2. Update Supabase client configuration
3. Update middleware for session handling
4. Update `env.d.ts` types

### 6.2 Phase 2: Auth Pages & Components

1. Create Shadcn/ui input components
2. Create auth form components
3. Create auth pages (login, register, forgot-password, reset-password)
4. Create auth API endpoints

### 6.3 Phase 3: Layout Integration

1. Create Header component
2. Create AuthControls component
3. Update Layout.astro with header
4. Test auth state display across pages

### 6.4 Phase 4: Existing Code Updates

1. Update `/api/flashcards` to use dynamic user ID
2. Update `/api/generations` to use dynamic user ID
3. Update `GenerationService` to accept user ID parameter
4. Maintain backward compatibility with DEFAULT_USER_ID for anonymous users

### 6.5 Phase 5: Testing & Cleanup

1. Test all auth flows end-to-end
2. Test anonymous user functionality preserved
3. Update environment configuration
4. Document deployment requirements

---

## 7. File Structure Summary

```
src/
├── components/
│   ├── auth/
│   │   ├── AuthFormWrapper.tsx
│   │   ├── EmailInput.tsx
│   │   ├── PasswordInput.tsx
│   │   ├── AuthButton.tsx
│   │   ├── AuthError.tsx
│   │   ├── LoginForm.tsx
│   │   ├── RegisterForm.tsx
│   │   ├── ForgotPasswordForm.tsx
│   │   └── ResetPasswordForm.tsx
│   ├── flashcards/
│   │   ├── FlashcardListView.tsx (new - PRD US-005, US-006, US-007)
│   │   ├── FlashcardEditModal.tsx (new)
│   │   ├── FlashcardDeleteConfirm.tsx (new)
│   │   └── FlashcardCreateForm.tsx (new)
│   ├── account/
│   │   ├── AccountSettings.tsx (new)
│   │   ├── ChangePasswordForm.tsx (new)
│   │   └── DeleteAccountConfirm.tsx (new)
│   ├── learn/
│   │   └── LearningSession.tsx (new - PRD US-008)
│   ├── layout/
│   │   ├── Header.astro
│   │   └── AuthControls.tsx
│   └── ui/
│       ├── input.tsx (new)
│       ├── card.tsx (new)
│       ├── dropdown-menu.tsx (new)
│       ├── avatar.tsx (new)
│       ├── dialog.tsx (new - for modals)
│       └── alert-dialog.tsx (new - for confirmations)
├── db/
│   └── supabase.client.ts (modified)
├── lib/
│   ├── auth.service.ts (new)
│   └── flashcard.service.ts (modified - add edit/delete methods)
├── middleware/
│   └── index.ts (modified)
├── pages/
│   ├── api/
│   │   ├── auth/
│   │   │   ├── register.ts
│   │   │   ├── login.ts
│   │   │   ├── logout.ts
│   │   │   ├── forgot-password.ts
│   │   │   ├── reset-password.ts
│   │   │   ├── change-password.ts (new)
│   │   │   ├── account.ts (new - DELETE for account deletion)
│   │   │   └── session.ts
│   │   └── flashcards.ts (modified - add PUT and DELETE methods)
│   ├── auth/
│   │   ├── login.astro
│   │   ├── register.astro
│   │   ├── forgot-password.astro
│   │   └── reset-password.astro
│   ├── flashcards.astro (new - PRD requirement)
│   ├── account.astro (new)
│   └── learn.astro (new - PRD US-008)
├── layouts/
│   └── Layout.astro (modified)
├── types.ts (modified)
└── env.d.ts (modified)
```

---

## 8. Environment Variables

### 8.1 Required Variables

| Variable | Description | Required |
|----------|-------------|----------|
| `SUPABASE_URL` | Supabase project URL | Yes (existing) |
| `SUPABASE_KEY` | Supabase anon/public key | Yes (existing) |
| `PUBLIC_SITE_URL` | Application URL for redirects | Yes (new) |

### 8.2 Supabase Dashboard Configuration

1. **Authentication Settings:**
   - Enable Email provider
   - Configure email templates for confirmation/reset
   - Set redirect URLs for password reset

2. **URL Configuration:**
   - Site URL: `https://your-domain.com`
   - Redirect URLs: 
     - `https://your-domain.com/auth/reset-password`
     - `http://localhost:3000/auth/reset-password` (development)

---

## 9. Dependencies

### 9.1 New NPM Packages

```json
{
  "@supabase/ssr": "^0.5.0"
}
```

### 9.2 Shadcn/ui Components to Add

```bash
npx shadcn-ui@latest add input
npx shadcn-ui@latest add card
npx shadcn-ui@latest add dropdown-menu
npx shadcn-ui@latest add avatar
npx shadcn-ui@latest add dialog
npx shadcn-ui@latest add alert-dialog
```

### 9.3 Spaced Repetition Library (for PRD US-008)

Consider using one of these open-source libraries:
- `ts-fsrs` - TypeScript implementation of FSRS (Free Spaced Repetition Scheduler)
- `supermemo` - Implementation of SuperMemo SM-2 algorithm

**Note**: Learning session (US-008) requires additional database schema for tracking:
- Last review date
- Next review date
- Review count
- Difficulty/ease factor
- Review history

---

## 10. Acceptance Criteria Mapping

### Top-Level US-004: Secure Access and Authentication (PRD lines 14-27)

| Criterion | Implementation |
|-----------|----------------|
| Dedicated login/registration pages | `/auth/login`, `/auth/register` pages |
| Login requires email and password | `LoginForm` component with validation |
| Registration requires email, password, confirmation | `RegisterForm` component with validation |
| Ad-hoc rule creation without login (line 22) | Existing generate functionality preserved with `DEFAULT_USER_ID` |
| Collections require login (line 23) | Middleware protection for `/collections/*` routes (future) |
| Login button in top-right corner (line 24) | `AuthControls` component in `Header` |
| Logout button in top-right corner (line 25) | Dropdown menu in `AuthControls` when authenticated |
| No external auth providers (line 26) | Only email/password auth implemented |
| Password recovery available (line 27) | `/auth/forgot-password` and `/auth/reset-password` pages |

### Top-Level US-003: Rule Collections (Foundation) (PRD lines 3-12)

| Criterion | Implementation |
|-----------|----------------|
| Collections require authentication (line 12) | `protectedRoutesMiddleware` for `/collections/*` |
| User ID available for data ownership | `locals.user.id` available in all routes |

### Detailed User Stories (PRD lines 78-150)

#### US-001: Registration (lines 78-84)

| Criterion | Implementation |
|-----------|----------------|
| Form with email and password | `RegisterForm` component |
| Account activation after verification | Supabase Auth handles activation |
| User logged in after registration | Auto-login in `/api/auth/register` |

#### US-002: Login (lines 86-92)

| Criterion | Implementation |
|-----------|----------------|
| Redirect to generation view | Redirect to `/generate` after login |
| Error message for invalid credentials | Error handling in `LoginForm` |
| Secure password storage | Supabase Auth handles hashing |

#### US-005: Edit Flashcards (lines 112-117)

| Criterion | Implementation |
|-----------|----------------|
| List of saved flashcards | `/flashcards` page with `FlashcardListView` |
| Edit mode for each flashcard | `FlashcardEditModal` component |
| Changes saved to database | PUT `/api/flashcards/:id` endpoint |

#### US-006: Delete Flashcards (lines 119-125)

| Criterion | Implementation |
|-----------|----------------|
| Delete option for each flashcard | Delete button in `FlashcardListView` |
| Confirmation before deletion | `FlashcardDeleteConfirm` dialog |
| Permanent deletion from database | DELETE `/api/flashcards/:id` endpoint |

#### US-007: Manual Flashcard Creation (lines 127-133)

| Criterion | Implementation |
|-----------|----------------|
| Add new flashcard button | Button in `/flashcards` page |
| Form with Front and Back fields | `FlashcardCreateForm` component |
| New flashcard appears in list | POST `/api/flashcards` with source="manual" |

#### US-008: Learning Session (lines 135-142)

| Criterion | Implementation |
|-----------|----------------|
| Spaced repetition algorithm | External library (ts-fsrs or supermemo) |
| Display front, reveal back | `LearningSession` component |
| User rates flashcard | Rating buttons update review schedule |
| Algorithm shows next flashcard | Based on spaced repetition logic |

**Note**: US-008 requires additional database schema (not covered in this auth spec)

#### US-009: Secure Access (lines 144-149)

| Criterion | Implementation |
|-----------|----------------|
| Only logged-in user sees their flashcards | Middleware checks `locals.user` |
| No access to other users' flashcards | Database queries filter by `user_id` |
| No sharing functionality | Not implemented (out of scope) |

### Additional PRD Requirements

#### Account Deletion (line 49)

| Requirement | Implementation |
|-------------|----------------|
| User can delete account and flashcards | DELETE `/api/auth/account` endpoint |
| Cascade deletion | Database foreign key constraints |

#### GDPR Compliance (lines 61-63)

| Requirement | Implementation |
|-------------|----------------|
| Right to data access | User can view all flashcards in `/flashcards` |
| Right to deletion | Account deletion endpoint |
| Secure data storage | Supabase handles encryption at rest |

---

## 11. Testing Checklist

### 11.1 Unit Tests
- [ ] Zod schema validation for all auth endpoints
- [ ] AuthService methods
- [ ] Error handling in API routes

### 11.2 Integration Tests
- [ ] Registration flow end-to-end
- [ ] Login flow end-to-end
- [ ] Password reset flow
- [ ] Session persistence across requests
- [ ] Logout clears session

### 11.3 Security Tests
- [ ] Cannot access protected routes without auth
- [ ] Invalid tokens rejected
- [ ] Password validation enforced
- [ ] Rate limiting active

### 11.4 Compatibility Tests
- [ ] Anonymous flashcard generation still works
- [ ] Existing flashcards accessible
- [ ] No breaking changes to current API contracts

### 11.5 Additional Feature Tests (PRD Requirements)
- [ ] Manual flashcard creation works (US-007)
- [ ] Flashcard editing saves correctly (US-005)
- [ ] Flashcard deletion with confirmation (US-006)
- [ ] Account deletion removes all user data (line 49)
- [ ] Learning session displays flashcards correctly (US-008)
- [ ] Spaced repetition algorithm updates review schedules (US-008)
- [ ] User can only see their own flashcards (US-009)

---

## 12. Database Schema Considerations

### 12.1 Required Schema Updates

#### Foreign Key Constraints for Cascade Deletion

```sql
-- Ensure flashcards are deleted when user is deleted
ALTER TABLE flashcards
DROP CONSTRAINT IF EXISTS flashcards_user_id_fkey,
ADD CONSTRAINT flashcards_user_id_fkey 
  FOREIGN KEY (user_id) 
  REFERENCES auth.users(id) 
  ON DELETE CASCADE;

-- Ensure generations are deleted when user is deleted
ALTER TABLE generations
DROP CONSTRAINT IF EXISTS generations_user_id_fkey,
ADD CONSTRAINT generations_user_id_fkey 
  FOREIGN KEY (user_id) 
  REFERENCES auth.users(id) 
  ON DELETE CASCADE;

-- Ensure error logs are deleted when user is deleted
ALTER TABLE generation_error_logs
DROP CONSTRAINT IF EXISTS generation_error_logs_user_id_fkey,
ADD CONSTRAINT generation_error_logs_user_id_fkey 
  FOREIGN KEY (user_id) 
  REFERENCES auth.users(id) 
  ON DELETE CASCADE;
```

#### New Table for Spaced Repetition (US-008)

```sql
CREATE TABLE flashcard_reviews (
  id SERIAL PRIMARY KEY,
  flashcard_id INTEGER NOT NULL REFERENCES flashcards(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  
  -- Review scheduling
  last_review_date TIMESTAMP WITH TIME ZONE,
  next_review_date TIMESTAMP WITH TIME ZONE NOT NULL,
  review_count INTEGER DEFAULT 0,
  
  -- Spaced repetition algorithm data
  ease_factor DECIMAL(3,2) DEFAULT 2.5,  -- SuperMemo SM-2
  interval_days INTEGER DEFAULT 0,
  
  -- Timestamps
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  
  UNIQUE(flashcard_id, user_id)
);

-- Index for efficient queries
CREATE INDEX idx_flashcard_reviews_user_next_review 
  ON flashcard_reviews(user_id, next_review_date);
```

### 12.2 Row Level Security (RLS) Policies

Ensure Supabase RLS policies are configured:

```sql
-- Flashcards: Users can only access their own
ALTER TABLE flashcards ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own flashcards"
  ON flashcards FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own flashcards"
  ON flashcards FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own flashcards"
  ON flashcards FOR UPDATE
  USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own flashcards"
  ON flashcards FOR DELETE
  USING (auth.uid() = user_id);

-- Similar policies for generations, generation_error_logs, and flashcard_reviews
```

---

## 13. Known Limitations and Future Considerations

### 13.1 Out of Scope for Initial Implementation

1. **Email Verification Enforcement**: Currently optional based on Supabase config
2. **Two-Factor Authentication**: Not required by PRD
3. **Social Login**: Explicitly excluded by PRD (line 26)
4. **Password Strength Meter**: Nice-to-have for UX
5. **Account Recovery Without Email**: Only email-based recovery supported
6. **Soft Delete**: Hard delete implemented for GDPR compliance
7. **Data Export**: GDPR right to portability not yet implemented

### 13.2 Spaced Repetition Implementation Notes

The learning session (US-008) is a complex feature requiring:
- Algorithm selection and configuration
- Review scheduling logic
- Performance tracking
- Session management
- Progress statistics

**Recommendation**: Implement this as a separate phase after core authentication is stable.

### 13.3 Anonymous User Data Migration

**Question for Product Owner**: What happens to flashcards created by anonymous users (DEFAULT_USER_ID) when they register?

**Options**:
1. Keep them separate (current spec)
2. Offer migration during registration
3. Automatically migrate based on session/cookie

**Current Spec Assumption**: Option 1 (keep separate) for simplicity.

---

## 14. Conflicts Resolved and Clarifications

This section documents conflicts found between the initial auth-spec and the PRD, and how they were resolved.

### 14.1 Critical Conflicts Resolved

#### Conflict 1: User Story Numbering Overlap
**Issue**: PRD contains two different numbering schemes:
- Lines 3-27: Top-level US-003 (Collections) and US-004 (Auth)
- Lines 78-150: Detailed US-001 through US-009

**Resolution**: This spec follows top-level requirements (lines 3-27) as primary, with detailed user stories (78-150) providing implementation details. Both are now properly mapped in Section 10.

#### Conflict 2: Registration Flow
**Issue**: 
- PRD US-001 (line 84): User should be "logged in" after registration
- Initial auth-spec: User redirected to login page

**Resolution**: Updated auth-spec to auto-login user after registration (Section 2.1.2, line 90-96). User is redirected to `/generate` with active session.

#### Conflict 3: Missing "My Flashcards" View
**Issue**: PRD mentions "My Flashcards" view (lines 45, 123, 131) but auth-spec didn't include it.

**Resolution**: Added `/flashcards` page (Section 2.4.1) with full CRUD functionality for flashcards (US-005, US-006, US-007).

#### Conflict 4: Missing Account Deletion
**Issue**: PRD requires account deletion (line 49) but auth-spec didn't include it.

**Resolution**: Added DELETE `/api/auth/account` endpoint (Section 3.1.1) and `/account` page (Section 2.4.2) with proper cascade deletion.

### 14.2 Missing Features Added

1. **Learning Session Page** (`/learn`): For spaced repetition (US-008)
2. **Account Settings Page** (`/account`): For password change and account deletion
3. **Flashcard Management Page** (`/flashcards`): For viewing, editing, deleting, and creating flashcards
4. **Database Schema Updates**: Foreign key constraints for cascade deletion and new table for review scheduling
5. **Additional API Endpoints**: 
   - PUT/DELETE `/api/flashcards/:id` for editing/deleting
   - POST `/api/auth/change-password` for password changes
   - DELETE `/api/auth/account` for account deletion

### 14.3 Assumptions Clarified

1. **Email Verification**: Optional, configured in Supabase dashboard
2. **Anonymous User Data**: Remains separate from authenticated user data (no automatic migration)
3. **Spaced Repetition Algorithm**: External library to be selected (ts-fsrs or supermemo recommended)
4. **Account Deletion**: Hard delete for GDPR compliance, with cascade to all related data
5. **Protected Routes**: `/flashcards`, `/learn`, `/account`, and `/collections` require authentication

### 14.4 PRD Ambiguities Requiring Clarification

The following items from the PRD need product owner clarification:

1. **Email Verification**: Should it be mandatory or optional? (Currently: optional)
2. **Anonymous Data Migration**: Should flashcards created before login be migrated to user account? (Currently: no)
3. **Spaced Repetition Algorithm**: Which specific algorithm/library should be used? (Currently: recommendation provided)
4. **Soft vs Hard Delete**: Should deleted flashcards/accounts be soft-deleted for recovery? (Currently: hard delete)
5. **Session Duration**: How long should user sessions last? (Currently: Supabase default)

### 14.5 Implementation Priority

Based on PRD analysis, suggested implementation order:

**Phase 1 (Core Auth)**: US-004 requirements
- Login, Registration, Password Recovery
- Session management
- Layout with auth controls

**Phase 2 (Flashcard Management)**: US-005, US-006, US-007
- My Flashcards page
- Edit, Delete, Create functionality
- Account settings and deletion

**Phase 3 (Learning)**: US-008
- Spaced repetition integration
- Learning session page
- Review scheduling

**Phase 4 (Collections)**: US-003
- Collections CRUD
- Rule management
- Version control for collections

