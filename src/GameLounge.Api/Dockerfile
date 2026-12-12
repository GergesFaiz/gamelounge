# Build from the repository root: docker build -f src/GameLounge.Api/Dockerfile .
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY global.json Directory.Build.props ./
COPY src/GameLounge.Domain/GameLounge.Domain.csproj src/GameLounge.Domain/
COPY src/GameLounge.Api/GameLounge.Api.csproj src/GameLounge.Api/
RUN dotnet restore src/GameLounge.Api/GameLounge.Api.csproj
COPY src/ src/
RUN dotnet publish src/GameLounge.Api/GameLounge.Api.csproj -c Release -o /app --no-restore /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
COPY --from=build /app ./
# Non-root user shipped with the official images.
USER $APP_UID
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
ENTRYPOINT ["dotnet", "GameLounge.Api.dll"]
