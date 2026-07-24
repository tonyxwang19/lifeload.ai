from fastapi import FastAPI, HTTPException
from urllib.parse import urlsplit
from pydantic_ai import ModelMessage
from pydantic_ai.usage import UsageLimits

from agent.main import build_agent
from agent.protocol import ChatRequest, ChatResponse, HealthResponse


app = FastAPI(title="LifeLoad Agent Gateway", version="0.1.0")
_histories: dict[str, list[ModelMessage]] = {}


@app.get("/health", response_model=HealthResponse)
async def health() -> HealthResponse:
    return HealthResponse()


@app.post("/chat", response_model=ChatResponse)
async def chat(request: ChatRequest) -> ChatResponse:
    try:
        agent = build_agent(
            request.provider,
            request.model,
            request.api_key,
            str(request.base_url),
        )
        result = await agent.run(
            request.message,
            deps=request.context,
            message_history=_histories.get(request.conversation_id, []),
            usage_limits=UsageLimits(request_limit=8, tool_calls_limit=5),
        )
        _histories[request.conversation_id] = result.all_messages()
        return ChatResponse(
            conversation_id=request.conversation_id,
            response=result.output,
        )
    except Exception as error:
        # Never include request data (especially the API key) in the response.
        endpoint = urlsplit(str(request.base_url))
        safe_endpoint = (
            f"{endpoint.scheme}://{endpoint.hostname}"
            f"{f':{endpoint.port}' if endpoint.port else ''}{endpoint.path}"
        )
        detail = (
            f"协议={request.provider}-compatible，model={request.model}，"
            f"实际 Base URL={safe_endpoint}；上游错误：{error}"
        )
        raise HTTPException(status_code=502, detail=detail) from error


@app.delete("/conversations/{conversation_id}", status_code=204)
async def clear_conversation(conversation_id: str) -> None:
    _histories.pop(conversation_id, None)
