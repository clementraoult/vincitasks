import pytest


@pytest.mark.parametrize(
    "methode, chemin",
    [
        ("get", "/health"),
        ("get", "/tasks"),
        ("post", "/tasks"),
    ],
)
def test_en_tetes_securite_presentes(client, methode, chemin):
    appel = getattr(client, methode)
    kwargs = {"json": {"title": "Test DAST"}} if methode == "post" else {}
    response = appel(chemin, **kwargs)

    assert response.headers["X-Content-Type-Options"] == "nosniff"
    assert "default-src 'none'" in response.headers["Content-Security-Policy"]
    assert response.headers["Cache-Control"] == "no-store"
    assert "camera=()" in response.headers["Permissions-Policy"]
    assert response.headers["Cross-Origin-Resource-Policy"] == "same-origin"
