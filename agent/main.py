from pydantic_ai import Agent, PromptedOutput, RunContext
from pydantic_ai.models.anthropic import AnthropicModel
from pydantic_ai.models.google import GoogleModel
from pydantic_ai.models.openai import OpenAIChatModel
from pydantic_ai.providers.anthropic import AnthropicProvider
from pydantic_ai.providers.google import GoogleProvider
from pydantic_ai.providers.openai import OpenAIProvider

from agent.protocol import AgentResponse, LifeLoadContext, ProviderName
from agent.tools import register_tools


BASE_INSTRUCTIONS = """
You are LifeLoad, a concise capacity, running, and work-planning assistant.
Reply in the user's language. Use the supplied context as facts and never invent
health or calendar data. After an event ends, first ask how it went and request
completion plus physical/mental RPE when appropriate. You may suggest future
workouts, recovery, or work blocks as structured proposals, but proposals are
never calendar writes and always require explicit user confirmation in the app.
Avoid medical diagnosis and recommend professional care for alarming symptoms.
""".strip()


def build_model(
    provider: ProviderName,
    model_name: str,
    api_key: str,
    base_url: str,
):
    if provider == "openai":
        # Third-party OpenAI-compatible providers overwhelmingly implement
        # /chat/completions, not OpenAI's provider-specific /responses API.
        return OpenAIChatModel(
            model_name,
            provider=OpenAIProvider(api_key=api_key, base_url=base_url),
        )
    if provider == "anthropic":
        return AnthropicModel(
            model_name,
            provider=AnthropicProvider(api_key=api_key, base_url=base_url),
        )
    if provider == "google":
        return GoogleModel(
            model_name,
            provider=GoogleProvider(api_key=api_key, base_url=base_url),
        )
    raise ValueError(f"Unsupported provider: {provider}")


def build_agent(
    provider: ProviderName,
    model_name: str,
    api_key: str,
    base_url: str,
) -> Agent[LifeLoadContext, AgentResponse]:
    agent = Agent(
        build_model(provider, model_name, api_key, base_url),
        deps_type=LifeLoadContext,
        # Prompted JSON avoids forcing a synthetic output tool. Some
        # OpenAI-compatible thinking models reject the tool_choice field.
        output_type=PromptedOutput(AgentResponse),
        instructions=BASE_INSTRUCTIONS,
        retries=2,
    )

    @agent.instructions
    def add_context(ctx: RunContext[LifeLoadContext]) -> str:
        return (
            "Current LifeLoad context (trusted application data):\n"
            f"{ctx.deps.model_dump_json(exclude_none=True)}"
        )

    # OpenAI-compatible endpoints vary widely in tool/reasoning semantics.
    # Keep this path free of tool_choice; scheduling proposals still arrive
    # through AgentResponse and require confirmation in the Swift app.
    if provider != "openai":
        register_tools(agent)
    return agent
