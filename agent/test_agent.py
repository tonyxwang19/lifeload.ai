import unittest

from fastapi.testclient import TestClient
from pydantic import ValidationError
from pydantic_ai.models.openai import OpenAIChatModel

from agent.gateway import app
from agent.main import build_agent
from agent.protocol import AgentResponse, ChatRequest


class AgentGatewayTests(unittest.TestCase):
    def test_health_endpoint(self) -> None:
        response = TestClient(app).get("/health")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ok"})

    def test_all_supported_providers_construct(self) -> None:
        configurations = ["openai", "anthropic", "google"]
        for provider in configurations:
            with self.subTest(provider=provider):
                self.assertIsNotNone(
                    agent := build_agent(
                        provider,
                        "custom-model",
                        "test-key",
                        "https://models.example.com/v1",
                    )
                )
                if provider == "openai":
                    self.assertIsInstance(agent.model, OpenAIChatModel)

    def test_custom_base_url_is_accepted(self) -> None:
        for provider in ("openai", "anthropic", "google"):
            with self.subTest(provider=provider):
                request = ChatRequest.model_validate(
                    {
                        "conversation_id": "conversation",
                        "provider": provider,
                        "model": "custom-model",
                        "base_url": "https://models.example.com/v1",
                        "api_key": "test-key",
                        "message": "hello",
                    }
                )
                self.assertEqual(str(request.base_url), "https://models.example.com/v1")
                self.assertIsNotNone(
                    build_agent(
                        request.provider,
                        request.model,
                        request.api_key,
                        str(request.base_url),
                    )
                )

    def test_api_key_is_required(self) -> None:
        with self.assertRaises(ValidationError):
            ChatRequest.model_validate(
                {
                    "conversation_id": "conversation",
                    "provider": "openai",
                    "model": "custom-model",
                    "base_url": "https://models.example.com/v1",
                    "api_key": "",
                    "message": "hello",
                }
            )

    def test_base_url_is_required(self) -> None:
        with self.assertRaises(ValidationError):
            ChatRequest.model_validate(
                {
                    "conversation_id": "conversation",
                    "provider": "openai",
                    "model": "custom-model",
                    "api_key": "test-key",
                    "message": "hello",
                }
            )

    def test_base_url_rejects_embedded_credentials(self) -> None:
        with self.assertRaises(ValidationError):
            ChatRequest.model_validate(
                {
                    "conversation_id": "conversation",
                    "provider": "openai",
                    "model": "custom-model",
                    "base_url": "https://secret@models.example.com/v1",
                    "api_key": "test-key",
                    "message": "hello",
                }
            )

    def test_response_defaults_to_no_calendar_proposals(self) -> None:
        response = AgentResponse(message="How did it go?")
        self.assertEqual(response.proposals, [])


if __name__ == "__main__":
    unittest.main()
