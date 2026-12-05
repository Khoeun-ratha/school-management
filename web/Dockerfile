# EduConnect web portal (Blazor Server, .NET 10).
#   docker build -t educonnect-web .
#   docker run -p 8080:8080 -e Api__Server=online -e Api__ServiceKeys__online=<secret> educonnect-web
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY EduConnect.Web.csproj .
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /app --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
ENV ASPNETCORE_ENVIRONMENT=Production \
    ASPNETCORE_HTTP_PORTS=8080 \
    Api__Server=online \
    Auth__ShowDemoAccounts=false \
    DataProtection__KeysPath=/app/keys
EXPOSE 8080
ENTRYPOINT ["dotnet", "EduConnect.Web.dll"]
