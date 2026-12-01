from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, EmailStr
from typing import Optional
from app.services.email_service import EmailService

router = APIRouter(prefix="/email", tags=["Email"])
email_service = EmailService()

class SendEmailRequest(BaseModel):
    to_email: EmailStr
    subject: str
    headline: str
    greeting: str
    body_text: str
    cta_label: Optional[str] = None
    cta_url: Optional[str] = None
    info_box: Optional[str] = None

class BookingReceiptEmailRequest(BaseModel):
    to_email: EmailStr
    customer_name: str
    receipt_number: str
    service_title: str
    workshop_name: str
    amount_pkr: str
    date_str: str

# Emails are queued by admins in the Firestore `mail` collection and delivered by
# the Firebase "Trigger Email" extension. These public endpoints stay closed so
# nobody can use the backend to send emails to arbitrary addresses.
_CLOSED = "Email sending is handled by CARFIXZI admins inside the app."


@router.post("/send")
async def send_custom_email(req: SendEmailRequest):
    raise HTTPException(status_code=403, detail=_CLOSED)


@router.post("/send-booking-receipt")
async def send_booking_receipt(req: BookingReceiptEmailRequest):
    raise HTTPException(status_code=403, detail=_CLOSED)
