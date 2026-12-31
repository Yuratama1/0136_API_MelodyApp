
BEGIN;

-- =========================================================
-- MELODY T-15E
-- Storage Bucket Setup and Access Policies
-- =========================================================

-- 1. PREFLIGHT
DO $$
BEGIN
    IF to_regclass('storage.buckets') IS NULL THEN
        RAISE EXCEPTION 'Required table storage.buckets does not exist';
    END IF;

    IF to_regclass('storage.objects') IS NULL THEN
        RAISE EXCEPTION 'Required table storage.objects does not exist';
    END IF;

    IF to_regclass('public.users') IS NULL THEN
        RAISE EXCEPTION 'Required table public.users does not exist';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_class
        WHERE oid = 'storage.objects'::regclass
          AND relrowsecurity = TRUE
    ) THEN
        RAISE EXCEPTION 'RLS is not enabled on storage.objects';
    END IF;
END;
$$;

-- 2. CREATE STORAGE BUCKETS
INSERT INTO storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
VALUES
(
    'catalog-audio',
    'catalog-audio',
    FALSE,
    52428800,
    ARRAY['audio/mpeg', 'audio/wav']::text[]
),
(
    'album-artwork',
    'album-artwork',
    TRUE,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
),
(
    'artist-images',
    'artist-images',
    TRUE,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
)
ON CONFLICT (id) DO NOTHING;

-- 3. VERIFY BUCKET CONFIGURATION
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'catalog-audio'
          AND name = 'catalog-audio'
          AND public = FALSE
          AND file_size_limit = 52428800
          AND allowed_mime_types =
              ARRAY['audio/mpeg', 'audio/wav']::text[]
    ) THEN
        RAISE EXCEPTION 'catalog-audio configuration mismatch';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'album-artwork'
          AND name = 'album-artwork'
          AND public = TRUE
          AND file_size_limit = 5242880
          AND allowed_mime_types =
              ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
    ) THEN
        RAISE EXCEPTION 'album-artwork configuration mismatch';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'artist-images'
          AND name = 'artist-images'
          AND public = TRUE
          AND file_size_limit = 5242880
          AND allowed_mime_types =
              ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
    ) THEN
        RAISE EXCEPTION 'artist-images configuration mismatch';
    END IF;
END;
$$;

-- =========================================================
-- 4. CATALOG AUDIO POLICIES
-- Private bucket:
-- Authenticated users can read.
-- Admin can insert, update, and delete.
-- =========================================================

CREATE POLICY melody_audio_authenticated_read
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'catalog-audio'
);

CREATE POLICY melody_audio_admin_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'catalog-audio'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_audio_admin_update
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id = 'catalog-audio'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
)
WITH CHECK (
    bucket_id = 'catalog-audio'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_audio_admin_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'catalog-audio'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

-- =========================================================
-- 5. ALBUM ARTWORK POLICIES
-- Public bucket:
-- Public object delivery is provided by the public bucket.
-- Admin controls authenticated listing and mutations.
-- =========================================================

CREATE POLICY melody_album_artwork_admin_select
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'album-artwork'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_album_artwork_admin_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'album-artwork'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_album_artwork_admin_update
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id = 'album-artwork'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
)
WITH CHECK (
    bucket_id = 'album-artwork'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_album_artwork_admin_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'album-artwork'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

-- =========================================================
-- 6. ARTIST IMAGES POLICIES
-- Public bucket:
-- Public object delivery is provided by the public bucket.
-- Admin controls authenticated listing and mutations.
-- =========================================================

CREATE POLICY melody_artist_images_admin_select
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'artist-images'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_artist_images_admin_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'artist-images'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_artist_images_admin_update
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id = 'artist-images'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
)
WITH CHECK (
    bucket_id = 'artist-images'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

CREATE POLICY melody_artist_images_admin_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'artist-images'
    AND EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.id = (SELECT auth.uid())
          AND u.role = 'admin'
    )
);

COMMIT;