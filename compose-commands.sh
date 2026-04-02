#!/usr/bin/env bash

# Docker Compose Quick Start Guide

## Building and Running

# Build all images
docker-compose build

# Start services in the background
docker-compose up -d

# View logs
docker-compose logs -f backend

# Stop services
docker-compose down

# Remove volumes (careful - deletes data!)
docker-compose down -v

## Development with Hot Reload

# Run with override for development mode
docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d

# The override file provides:
# - Backend: volume mount at ./backend for code sync
# - Frontend: Vite dev server with hot module replacement

## Health Checks

# Check service status
docker-compose ps

# Check specific service
docker-compose ps backend

## Database Operations

# Connect to PostgreSQL
docker-compose exec db psql -U postgres -d your_db

# Run migrations
docker-compose exec backend alembic upgrade head

# Create migration
docker-compose exec backend alembic revision --autogenerate -m "Description"

## Redis Operations

# Connect to Redis CLI
docker-compose exec redis redis-cli

# Flush all data
docker-compose exec redis redis-cli FLUSHALL

## Useful Commands

# View container logs
docker-compose logs backend
docker-compose logs frontend
docker-compose logs db

# Execute commands in running container
docker-compose exec backend bash
docker-compose exec frontend sh

# Pull latest images
docker-compose pull

# Rebuild without cache
docker-compose build --no-cache

# Clean up unused resources
docker system prune -a
