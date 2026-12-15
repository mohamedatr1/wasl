"""Transactional email delivery (password reset).

Providers:
- SmtpEmailProvider: real delivery via SMTP (SMTP_HOST/PORT/USER/PASSWORD/TLS).
- ConsoleEmailProvider: dev fallback — logs that a message would be sent
  (recipient domain + subject only, never the body or any token) and reports
  not-delivered. Used automatically when SMTP_HOST is unset.

Delivery failures never raise into request handling: senders log the failure
and return False so auth endpoints keep their non-enumerating responses.
"""
import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.config import get_settings

logger = logging.getLogger("wasl.email")

_SUBJECTS = {
    "en": "Reset your WASL password",
    "fr": "Réinitialisez votre mot de passe WASL",
    "ar": "إعادة تعيين كلمة مرور WASL",
}
_BODIES = {
    "en": (
        "We received a request to reset your WASL password.\n\n"
        "Your reset code is: {token}\n\n"
        "Enter this code on the password-reset screen in the app to choose a new password. "
        "The code expires soon and can be used once. If you did not request this, ignore this email."
    ),
    "fr": (
        "Nous avons reçu une demande de réinitialisation de votre mot de passe WASL.\n\n"
        "Votre code de réinitialisation est : {token}\n\n"
        "Saisissez ce code sur l'écran de réinitialisation dans l'application pour choisir un nouveau mot de passe. "
        "Le code expire bientôt et ne peut être utilisé qu'une fois. Si vous n'avez pas fait cette demande, ignorez cet email."
    ),
    "ar": (
        "تلقينا طلبًا لإعادة تعيين كلمة مرور حساب WASL الخاص بك.\n\n"
        "رمز إعادة التعيين الخاص بك هو: {token}\n\n"
        "أدخل هذا الرمز في شاشة إعادة تعيين كلمة المرور داخل التطبيق لاختيار كلمة مرور جديدة. "
        "ينتهي الرمز قريبًا ويمكن استخدامه مرة واحدة فقط. إذا لم تطلب هذا، تجاهل هذا البريد."
    ),
}


class ConsoleEmailProvider:
    """Dev fallback: never delivers, never logs message bodies or tokens."""

    def send(self, to: str, subject: str, body: str) -> bool:
        domain = to.split("@")[-1] if "@" in to else "?"
        logger.info(
            "email not delivered (SMTP_HOST unset; console provider)",
            extra={"context": {"to_domain": domain, "subject": subject}},
        )
        return False


class SmtpEmailProvider:
    def __init__(self, settings):
        self.host = settings.smtp_host
        self.port = int(settings.smtp_port)
        self.user = settings.smtp_user or ""
        self.password = settings.smtp_password or ""
        self.from_addr = settings.smtp_from or "no-reply@wasl.dz"
        self.use_tls = bool(settings.smtp_tls)

    def send(self, to: str, subject: str, body: str) -> bool:
        msg = EmailMessage()
        msg["From"] = self.from_addr
        msg["To"] = to
        msg["Subject"] = subject
        msg.set_content(body)
        try:
            with smtplib.SMTP(self.host, self.port, timeout=10) as smtp:
                if self.use_tls:
                    smtp.starttls(context=ssl.create_default_context())
                if self.user:
                    smtp.login(self.user, self.password)
                smtp.send_message(msg)
            logger.info("email delivered via SMTP", extra={"context": {"to_domain": to.split("@")[-1], "subject": subject}})
            return True
        except Exception as exc:  # never raise into request handling
            logger.error("email delivery failed", extra={"context": {"error": str(exc), "subject": subject}})
            return False


_provider = None


def get_email_provider():
    global _provider
    if _provider is None:
        settings = get_settings()
        _provider = SmtpEmailProvider(settings) if settings.smtp_host else ConsoleEmailProvider()
    return _provider


def send_password_reset_email(to_email: str, raw_token: str, locale: str = "en") -> bool:
    lang = locale if locale in _SUBJECTS else "en"
    return get_email_provider().send(
        to_email,
        _SUBJECTS[lang],
        _BODIES[lang].format(token=raw_token),
    )
