from pydantic_ai import Agent

from agent.protocol import AgentResponse, LifeLoadContext


def register_tools(agent: Agent[LifeLoadContext, AgentResponse]) -> None:
    @agent.tool_plain
    def calculate_training_load(duration_minutes: int, rpe: int) -> int:
        """Calculate session load from duration in minutes and an RPE from 0 to 10."""
        if duration_minutes < 0:
            raise ValueError("duration_minutes must not be negative")
        if not 0 <= rpe <= 10:
            raise ValueError("rpe must be between 0 and 10")
        return duration_minutes * rpe
