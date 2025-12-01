"""
User service for managing anonymous users.
"""
from datetime import datetime
from typing import Optional
from sqlalchemy.orm import Session
from app.models.user import User


class UserService:
    """Service for user management operations."""
    
    def __init__(self, db: Session):
        self.db = db
    
    def get_or_create_user(
        self,
        anonymous_id: str,
        ip_address: Optional[str] = None,
        platform: Optional[str] = None,
        app_version: Optional[str] = None
    ) -> User:
        """
        Get existing user by anonymous_id or create a new one.
        Also updates last_seen_at and other metadata.
        
        Args:
            anonymous_id: UUID from iOS Keychain
            ip_address: Client IP address
            platform: Platform identifier ('ios')
            app_version: App version string
        
        Returns:
            User instance
        """
        user = self.db.query(User).filter(User.anonymous_id == anonymous_id).first()
        
        now = datetime.utcnow()
        
        if user is None:
            # Create new user
            user = User(
                anonymous_id=anonymous_id,
                created_at=now,
                updated_at=now,
                last_ip=ip_address,
                last_seen_at=now,
                platform=platform,
                app_version=app_version,
                is_pro=False
            )
            self.db.add(user)
            self.db.commit()
            self.db.refresh(user)
        else:
            # Update existing user's metadata
            user.last_seen_at = now
            user.updated_at = now
            if ip_address:
                user.last_ip = ip_address
            if platform:
                user.platform = platform
            if app_version:
                user.app_version = app_version
            self.db.commit()
            self.db.refresh(user)
        
        return user
    
    def get_user_by_anonymous_id(self, anonymous_id: str) -> Optional[User]:
        """Get user by anonymous_id without creating."""
        return self.db.query(User).filter(User.anonymous_id == anonymous_id).first()
    
    def is_pro_user(self, user: User) -> bool:
        """
        Check if user has active pro subscription.
        
        Returns:
            True if user is pro and subscription is valid
        """
        if not user.is_pro:
            return False
        
        # Lifetime users never expire
        if user.pro_type == "lifetime":
            return True
        
        # Check expiration for subscription users
        if user.pro_expire_at and user.pro_expire_at > datetime.utcnow():
            return True
        
        return False
