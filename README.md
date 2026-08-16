# InstaClone

A small Instagram-style social app built with Laravel 7: user accounts, profiles, image posts, and a
follow graph that drives a personalised feed.

![PHP](https://img.shields.io/badge/PHP-7.4-777BB4?logo=php&logoColor=white)
![Laravel](https://img.shields.io/badge/Laravel-7.x-FF2D20?logo=laravel&logoColor=white)
![Vue](https://img.shields.io/badge/Vue-2.x-4FC08D?logo=vue.js&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-bundled-003B57?logo=sqlite&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-black)

> **About this repository.** I wrote this in **April 2020** while learning Laravel, and the
> application code is preserved exactly as it was then. In **August 2026** I repackaged it: proper
> README, a Docker setup so it actually runs, a license, and some housekeeping. The code itself was
> not modernised, and this README does not pretend it was. See [Maintenance](#maintenance) and
> [Known limitations](#known-limitations).

---

## What it does

- **Accounts and auth.** Registration, login, password reset and email-verification flows.
- **Automatic profile provisioning.** Creating a user creates their profile and sends a welcome
  email, both hung off a single Eloquent model event.
- **Image posts.** Upload an image with a caption. Every upload is resized server-side before it is
  stored.
- **Editable profiles.** Title, description, external URL and avatar, with the avatar resized on
  upload the same way posts are.
- **Follow and unfollow.** A single idempotent endpoint backed by a many-to-many pivot, driven from
  the UI by a small Vue component.
- **Personalised feed.** The home page shows posts from the people you follow, newest first,
  paginated.

## How it works

The parts worth actually reading:

**The feed avoids the N+1 it would otherwise walk into.** `PostController@index` collects the
followed users' ids with `pluck`, then fetches their posts in one query with the author eager-loaded:

```php
$users = auth()->user()->following()->pluck('profiles.user_id');
$posts = Post::whereIn('user_id', $users)->with('user')->latest()->paginate(5);
```

Without `with('user')` this would issue one extra query per post rendered.

**Follow and unfollow are the same endpoint.** `FollowsController@store` calls `toggle()` on the
pivot relation, so the operation is idempotent. There is no separate unfollow route, no
check-then-insert race, and no duplicate rows:

```php
return auth()->user()->following()->toggle($user->profile);
```

The Vue `FollowButton` component posts to it and flips its own label from the response. A `401`
redirects to the login page rather than failing silently.

**Profile counts are cached, because they are the expensive part of a cheap page.** Post, follower
and following counts each go through `Cache::remember` on a 30-second TTL under a per-user key, so a
profile that gets refreshed repeatedly does not re-count the pivot table every time:

```php
$followersCount = Cache::remember('count.followers.'.$user->id, now()->addSeconds(30),
    function () use ($user) { return $user->profile->followers->count(); });
```

**Uploads are normalised on the way in, not on the way out.** `intervention/image` crops each upload
to a fixed square as it is stored, posts to 1200x1200 and avatars to 1000x1000, so the app never
serves an unbounded original and the templates never need to reason about aspect ratio.

**Authorisation is a policy, not an inline check.** `ProfilePolicy@update` is the single place that
decides who may edit a profile, and both the edit form and the update handler call
`$this->authorize('update', $user->profile)`. Guarding the `GET` as well as the `PATCH` means you
cannot even reach the form for someone else's profile.

**New users are provisioned by a model event.** The `User` model's `boot()` hook listens for
`created` and does the profile creation and the welcome mail in one place, so nothing can create a
user that ends up without a profile.

## Data model

```
users ──1:1──> profiles
  │
  └──1:N──> posts

users <──M:N──> profiles        (profile_user pivot: the follow graph)
```

| Table | Columns beyond timestamps |
|---|---|
| `users` | `name`, `email`, `username`, `password`, `email_verified_at` |
| `profiles` | `user_id` (indexed), `title`, `desc`, `url`, `image` |
| `posts` | `user_id` (indexed), `caption`, `image` |
| `profile_user` | `profile_id`, `user_id` |

Following is modelled as `User belongsToMany Profile`, and the inverse, `Profile belongsToMany User`,
is read as that profile's followers. One pivot table, both directions.

## Routes

| Method | Path | Handler | Access |
|---|---|---|---|
| `GET` | `/` | `PostController@index` (feed) | authenticated |
| `GET` | `/p/create` | `PostController@create` | authenticated |
| `POST` | `/p` | `PostController@store` | authenticated |
| `GET` | `/p/{post}` | `PostController@show` | authenticated |
| `POST` | `/follow/{user}` | `FollowsController@store` (toggle) | authenticated |
| `GET` | `/profile/{user}` | `ProfileController@index` | public |
| `GET` | `/profile/{user}/edit` | `ProfileController@edit` | owner only |
| `PATCH` | `/profile/{user}` | `ProfileController@update` | owner only |

Plus the standard `Auth::routes()` set from `laravel/ui`.

## Stack

| Layer | Choice |
|---|---|
| Framework | Laravel 7 |
| Language | PHP 7.4 (Laravel 7 predates PHP 8 support) |
| Database | SQLite by default, no server to provision |
| Templating | Blade |
| Interactivity | Vue 2 single-file component, axios |
| Styling | Bootstrap 4 |
| Assets | Laravel Mix over webpack |
| Images | intervention/image |
| Auth scaffold | laravel/ui |
| Debugging | Laravel Telescope |

## Running it

### Docker, the short way

```bash
git clone https://github.com/omarmfouad25/instaclone-laravel.git
cd instaclone-laravel
docker compose up --build
```

Then open **http://localhost:8000**. The entrypoint creates `.env`, generates the app key, creates
the SQLite file, runs the migrations and links storage on first boot. It is idempotent, so
restarting does not wipe your data.

### Without Docker

Requires PHP 7.4 with the `gd`, `zip` and `pdo_sqlite` extensions, plus Composer.

```bash
composer install
cp .env.example .env
php artisan key:generate

touch database/database.sqlite
php artisan migrate
php artisan storage:link

npm install && npm run dev     # only if you want to rebuild the frontend assets
php artisan serve
```

Register an account to get started. The welcome email is written to `storage/logs/laravel.log`
rather than sent, because `.env.example` ships with `MAIL_MAILER=log`.

## Project structure

```
app/
  Http/Controllers/
    PostController.php        feed, upload, single post
    ProfileController.php     profile view, edit, update, count caching
    FollowsController.php     the follow toggle
  Policies/ProfilePolicy.php  owner-only profile editing
  Mail/NewUserWelcomeMail.php
  User.php  Profile.php  Post.php
database/migrations/          users, profiles, posts, and the follow pivot
resources/
  views/                      Blade templates
  js/components/FollowButton.vue
routes/web.php
docker/entrypoint.sh          idempotent first-run bootstrap
```

## Known limitations

Stated plainly, because this repository is preserved rather than rewritten:

- **No meaningful test coverage.** `tests/` contains only the two Laravel stubs.
- **Laravel 7 and PHP 7.4 are both past end of life.** Fine for running locally, not something to
  deploy. Upgrading to a current Laravel is five major versions of work and is deliberately out of
  scope for this repackage.
- **No delete.** Posts and profiles can be created and edited, never removed.
- **The feed shows only followed users**, so a brand new account sees an empty page until it follows
  someone.
- **Pagination is fixed at five posts**, with no infinite scroll.
- **`ProfilePolicy` has one implemented method.** `update` is real, the other six are generated
  stubs.
- **You can follow yourself.** The follow button renders on your own profile and the toggle endpoint
  does not exclude the current user.
- **Debug leftovers from 2020 remain in `FollowButton.vue`**, including a `console.log` and an unused
  `test()` method. Left in place rather than quietly cleaned, because the point of this repository is
  what I wrote then.

## Maintenance

**August 2026 repackage.** No application code was changed.

- Removed a `.env` that had been committed in 2020. It went in through a GitHub web upload, which
  bypassed the `.gitignore` entry that was already there. No cloud or third-party production
  credentials were in it: the AWS and Pusher fields were empty. Git history was deliberately left
  intact so the original 2020 commits and their dates survive.
- Replaced the stock Laravel framework README with this one.
- Added a Docker setup so the app runs with one command.
- Pointed `.env.example` at SQLite and the log mailer so a fresh clone works with no configuration.
  It previously defaulted to MySQL and SMTP, and registration failed without credentials.
- Closed 17 stale Dependabot pull requests. The app is not deployed anywhere and stays pinned to
  Laravel 7 by choice.
- Added an MIT license, which the repository never had.
- **Fixed the default avatar, which 404'd on every fresh clone.** `Profile::profileImage()` falls
  back to a specific file under `storage/app/public/profile/`, but that directory is gitignored, so
  the fallback image had never been in the repository. The image itself was sitting orphaned in the
  repository root as `default male.png`, referenced by nothing. It is now committed at the path the
  model actually looks for. No code was changed to achieve this.
- Renamed the repository from `-InstaClone_v1`, which began with a hyphen.

Verified after repackaging, rather than assumed: the image builds, the container boots, migrations
run, and registering an account creates the user, auto-creates their profile through the model hook,
and writes the welcome email to the log. Login, feed and profile pages were all rendered in a
browser and checked.

## License

MIT. See [LICENSE](LICENSE).

Built by [Omar Fouad](https://github.com/omarmfouad25).
