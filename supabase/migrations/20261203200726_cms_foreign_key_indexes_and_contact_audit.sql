CREATE INDEX IF NOT EXISTS idx_announcements_created_by ON public.announcements(created_by);
CREATE INDEX IF NOT EXISTS idx_articles_author_user_id ON public.articles(author_user_id);
CREATE INDEX IF NOT EXISTS idx_articles_category_id ON public.articles(category_id);
CREATE INDEX IF NOT EXISTS idx_articles_reviewer_user_id ON public.articles(reviewer_user_id);
CREATE INDEX IF NOT EXISTS idx_banners_created_by ON public.banners(created_by);
CREATE INDEX IF NOT EXISTS idx_cms_pages_created_by ON public.cms_pages(created_by);
CREATE INDEX IF NOT EXISTS idx_faqs_created_by ON public.faqs(created_by);
CREATE INDEX IF NOT EXISTS idx_portfolio_projects_created_by ON public.portfolio_projects(created_by);

DROP TRIGGER IF EXISTS audit_contact_messages ON public.contact_messages;
CREATE TRIGGER audit_contact_messages AFTER INSERT OR UPDATE OR DELETE ON public.contact_messages
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
