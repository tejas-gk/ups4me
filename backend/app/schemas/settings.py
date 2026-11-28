from __future__ import annotations

from pydantic import BaseModel, Field


class GstSettingOut(BaseModel):
    gst_rate: float


class GstSettingIn(BaseModel):
    gst_rate: float = Field(ge=0, le=100)


class ServiceChargeOut(BaseModel):
    service_charge: float


class ServiceChargeIn(BaseModel):
    service_charge: float = Field(ge=0, le=1_000_000)
