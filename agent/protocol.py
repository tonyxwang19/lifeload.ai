from datetime import datetime
from typing import Literal

from pydantic import AnyHttpUrl, BaseModel, Field, field_validator


ProviderName = Literal["openai", "anthropic", "google"]


class CalendarEventContext(BaseModel):
    event_id: str
    title: str
    category: str
    started_at: datetime
    ended_at: datetime
    duration_minutes: int = Field(ge=0)


class LifeLoadContext(BaseModel):
    goal: str = ""
    running_goal: str = ""
    work_goal: str = ""
    planning_style: str = "balanced"
    trigger: Literal["user", "event_ended", "morning", "evening"] = "user"
    event: CalendarEventContext | None = None


class ChatRequest(BaseModel):
    conversation_id: str
    provider: ProviderName
    model: str = Field(min_length=1)
    base_url: AnyHttpUrl
    api_key: str = Field(min_length=1)
    message: str = Field(min_length=1)
    context: LifeLoadContext = Field(default_factory=LifeLoadContext)

    @field_validator("base_url")
    @classmethod
    def validate_base_url(cls, value: AnyHttpUrl) -> AnyHttpUrl:
        if value.username or value.password or value.query or value.fragment:
            raise ValueError(
                "base_url must not contain credentials, query parameters, or fragments"
            )
        return value


class ScheduleProposal(BaseModel):
    title: str
    kind: Literal["running", "recovery", "task"]
    start_at: datetime
    duration_minutes: int = Field(ge=5, le=480)
    reason: str


class AgentResponse(BaseModel):
    message: str
    proposals: list[ScheduleProposal] = Field(default_factory=list)


class ChatResponse(BaseModel):
    conversation_id: str
    response: AgentResponse


class HealthResponse(BaseModel):
    status: Literal["ok"] = "ok"
